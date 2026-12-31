#!/usr/bin/env python3
"""
Quiz History content import (Devis AD202610-13 §2.1 "Import du contenu").

Turns a content folder into ONE idempotent SQL transaction that upserts a
universe, its chapters (with their map scenes), levels and questions.
Run the SQL with the service role (Supabase SQL editor, or psql on the DB).
Re-running the same folder is safe: rows are matched by their natural keys
(universe id, chapter number, level number, question position).

Content folder layout (see backend/supabase/seeds/quiz_history/prophets/):

    universe.json        universe + chapters meta, paths to the map scenes
    maps/*.json          one scene per chapter + the universe scene (sky cap)
    levels.csv           chapter, level, title_<lang>…, pass_ajr, energy_cost
    questions.csv        chapter, level, position, question_<lang>…,
                         question_after_<lang>…, arabic_text, transliteration,
                         audio_url, option_<a-d>_<lang>…, correct (A-D),
                         explanation_<lang>…, ajr

    (or content.xlsx with two sheets named "levels" and "questions", same
     columns; needs `pip install openpyxl`)

<lang> is one of: en fr ar de nl tr id ur bn ms ru. Only `en` is required;
the app falls back to English for missing languages.

Usage:
    python3 backend/supabase/tools/quiz_history_import.py \
        backend/supabase/seeds/quiz_history/prophets -o /tmp/prophets.sql

Options:
    -o FILE          write the SQL to FILE (default: stdout)
    --arts FILE      Dart registry of map arts, used to warn about unknown
                     keywords (default: the app's generated ui_map_arts.dart)
"""
import argparse
import csv
import json
import os
import re
import sys

LANGS = ['en', 'fr', 'ar', 'de', 'nl', 'tr', 'id', 'ur', 'bn', 'ms', 'ru']
LETTERS = 'abcd'
HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_ARTS = os.path.normpath(os.path.join(
    HERE, '../../../nour_app/lib/src/core/design_system/src/components/quiz_map/ui_map_arts.dart'))

errors, warnings = [], []


def err(msg):
    errors.append(msg)


def warn(msg):
    warnings.append(msg)


# ----------------------------------------------------------------------------
# Reading
# ----------------------------------------------------------------------------
def read_rows(folder, name):
    csv_path = os.path.join(folder, f'{name}.csv')
    if os.path.exists(csv_path):
        with open(csv_path, newline='', encoding='utf-8-sig') as f:
            return [{(k or '').strip(): (v or '').strip() for k, v in row.items()} for row in csv.DictReader(f)]
    xlsx_path = os.path.join(folder, 'content.xlsx')
    if os.path.exists(xlsx_path):
        try:
            import openpyxl  # noqa: WPS433
        except ImportError:
            sys.exit('content.xlsx found but openpyxl is not installed: pip install openpyxl (or export the sheets as CSV)')
        wb = openpyxl.load_workbook(xlsx_path, read_only=True, data_only=True)
        if name not in wb.sheetnames:
            sys.exit(f'content.xlsx has no sheet named "{name}"')
        rows = list(wb[name].iter_rows(values_only=True))
        header = [str(h or '').strip() for h in rows[0]]
        return [{header[i]: ('' if v is None else str(v).strip()) for i, v in enumerate(r) if i < len(header)}
                for r in rows[1:] if any(v not in (None, '') for v in r)]
    sys.exit(f'missing {name}.csv (or content.xlsx) in {folder}')


def localized(row, prefix, required=True, where=''):
    out = {lang: row[f'{prefix}_{lang}'] for lang in LANGS if row.get(f'{prefix}_{lang}')}
    if required and 'en' not in out:
        err(f'{where}: {prefix}_en is required')
    return out


def load_json(folder, ref, where):
    if isinstance(ref, dict):
        return ref
    path = os.path.join(folder, ref)
    if not os.path.exists(path):
        err(f'{where}: map file not found: {ref}')
        return {}
    with open(path, encoding='utf-8') as f:
        try:
            return json.load(f)
        except json.JSONDecodeError as e:
            err(f'{where}: invalid JSON in {ref}: {e}')
            return {}


def known_art_keys(path):
    if not path or not os.path.exists(path):
        return None
    with open(path, encoding='utf-8') as f:
        return set(re.findall(r"^\s*'([a-z0-9_]+)':\s*UIMapArts\.", f.read(), re.M))


# ----------------------------------------------------------------------------
# Validation
# ----------------------------------------------------------------------------
def is_num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def check_layers(layers, where, keys):
    if not isinstance(layers, list):
        err(f'{where}: "layers" must be a list')
        return
    for i, layer in enumerate(layers):
        w = f'{where} layer #{i}'
        if not isinstance(layer, dict) or not isinstance(layer.get('k'), str):
            err(f'{w}: needs a "k" keyword')
            continue
        for field in ('x', 'y', 'w'):
            if not is_num(layer.get(field)):
                err(f'{w} ({layer["k"]}): "{field}" must be a number')
        if 'h' in layer and not is_num(layer['h']):
            err(f'{w} ({layer["k"]}): "h" must be a number')
        if keys is not None and layer['k'] not in keys:
            warn(f'{w}: unknown art keyword "{layer["k"]}" (the app skips it; run `make gen-map-arts` after adding its SVG)')


def check_points(points, where, name):
    if not isinstance(points, list) or not all(
            isinstance(p, list) and len(p) == 2 and all(is_num(c) for c in p) for p in points):
        err(f'{where}: "{name}" must be a list of [x, y]')
        return False
    return True


def check_scene(scene, where, keys, levels_count=None):
    if not scene:
        return
    if scene.get('v') != 1:
        err(f'{where}: "v" must be 1')
    if not is_num(scene.get('h')) or scene['h'] <= 0:
        err(f'{where}: "h" (tile height, design units for a 393 wide screen) must be > 0')
    check_layers(scene.get('layers', []), where, keys)
    if levels_count is not None:
        if check_points(scene.get('path', []), where, 'path') and len(scene.get('path', [])) < 2:
            err(f'{where}: "path" needs at least 2 points')
        pads = scene.get('pads', [])
        if check_points(pads, where, 'pads') and len(pads) < levels_count:
            warn(f'{where}: {len(pads)} pads for {levels_count} levels; the app spreads the missing ones along the path')


# ----------------------------------------------------------------------------
# SQL
# ----------------------------------------------------------------------------
def q(s):
    return "'" + str(s).replace("'", "''") + "'"


def qj(obj):
    return q(json.dumps(obj, ensure_ascii=False, separators=(',', ':'))) + '::jsonb'


def qn(v):
    return 'null' if v is None or v == '' else str(int(v))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('folder')
    ap.add_argument('-o', '--out')
    ap.add_argument('--arts', default=DEFAULT_ARTS)
    args = ap.parse_args()
    folder = args.folder
    keys = known_art_keys(args.arts)
    if keys is None:
        warn(f'art registry not found ({args.arts}): keywords are not checked')

    with open(os.path.join(folder, 'universe.json'), encoding='utf-8') as f:
        universe = json.load(f)
    uid = universe.get('id', '')
    if not re.fullmatch(r'[a-z0-9_]{2,40}', uid):
        err('universe.json: "id" must match [a-z0-9_]{2,40}')
    if 'en' not in universe.get('title', {}):
        err('universe.json: title.en is required')
    universe_map = load_json(folder, universe.get('map', {}), 'universe.json')
    if universe_map:
        if universe_map.get('v') != 1:
            err('universe map: "v" must be 1')
        for cap in ('top', 'bottom'):
            if cap in universe_map:
                check_scene({'v': 1, **universe_map[cap]}, f'universe map "{cap}"', keys)

    level_rows = read_rows(folder, 'levels')
    question_rows = read_rows(folder, 'questions')

    chapters = {}
    for c in universe.get('chapters', []):
        n = c.get('number')
        if not isinstance(n, int) or n < 1:
            err(f'universe.json chapter: "number" must be a positive integer ({n!r})')
            continue
        if n in chapters:
            err(f'universe.json: chapter {n} is listed twice')
        if 'en' not in c.get('title', {}):
            err(f'chapter {n}: title.en is required')
        chapters[n] = {**c, 'map': load_json(folder, c.get('map', {}), f'chapter {n}')}

    levels = {}
    for i, r in enumerate(level_rows, 2):
        where = f'levels row {i}'
        try:
            key = (int(r['chapter']), int(r['level']))
        except (KeyError, ValueError):
            err(f'{where}: chapter and level must be numbers')
            continue
        if key[0] not in chapters:
            err(f'{where}: chapter {key[0]} is not in universe.json')
        if key in levels:
            err(f'{where}: level {key} is listed twice')
        energy = int(r.get('energy_cost') or 1)
        if not 0 <= energy <= 10:
            err(f'{where}: energy_cost must be between 0 and 10')
        levels[key] = {'title': localized(r, 'title', where=where), 'pass_ajr': r.get('pass_ajr') or None,
                       'energy_cost': energy, 'questions': {}}

    for i, r in enumerate(question_rows, 2):
        where = f'questions row {i}'
        try:
            key = (int(r['chapter']), int(r['level']))
            pos = int(r['position'])
        except (KeyError, ValueError):
            err(f'{where}: chapter, level and position must be numbers')
            continue
        if key not in levels:
            err(f'{where}: level {key} is not in levels.csv')
            continue
        if pos in levels[key]['questions']:
            err(f'{where}: position {pos} is used twice in level {key}')
        options = []
        for letter in LETTERS:
            opt = localized(r, f'option_{letter}', required=False)
            if not opt:
                break
            if 'en' not in opt:
                err(f'{where}: option_{letter}_en is required')
            options.append(opt)
        if not 2 <= len(options) <= 4:
            err(f'{where}: 2 to 4 options are needed (A, B, C, D, without gaps)')
        correct = (r.get('correct') or '').strip().upper()
        if correct not in 'ABCD'[:len(options)] or not correct:
            err(f'{where}: correct must be one of {"ABCD"[:len(options)]}')
        audio = r.get('audio_url') or None
        if audio and not audio.startswith('https://'):
            err(f'{where}: audio_url must start with https://')
        ajr = int(r.get('ajr') or 5)
        if not 1 <= ajr <= 100:
            err(f'{where}: ajr must be between 1 and 100')
        levels[key]['questions'][pos] = {
            'prompt': localized(r, 'question', where=where),
            'prompt_after': localized(r, 'question_after', required=False) or None,
            'arabic_text': r.get('arabic_text') or None,
            'transliteration': r.get('transliteration') or None,
            'audio_url': audio,
            'options': options,
            'correct': 'ABCD'.index(correct) + 1 if correct else 1,
            'explanation': localized(r, 'explanation', required=False) or None,
            'ajr': ajr,
        }

    for key, lv in levels.items():
        n = len(lv['questions'])
        if n == 0:
            warn(f'level {key} has no question: it is hidden in the app until it gets some')
        elif not 8 <= n <= 10:
            warn(f'level {key} has {n} questions (the spec says 8 to 10)')
    for n, c in chapters.items():
        count = sum(1 for k in levels if k[0] == n)
        check_scene(c['map'], f'chapter {n} map', keys, levels_count=count)

    for w in warnings:
        print(f'warning: {w}', file=sys.stderr)
    if errors:
        for e in errors:
            print(f'error: {e}', file=sys.stderr)
        sys.exit(f'{len(errors)} error(s), nothing generated')

    # ------------------------------------------------------------------ SQL
    out = []
    w = out.append
    w('-- Generated by backend/supabase/tools/quiz_history_import.py. Do not edit by hand.')
    w(f'-- Universe "{uid}": {len(chapters)} chapter(s), {len(levels)} level(s), '
      f'{sum(len(l["questions"]) for l in levels.values())} question(s).')
    w('begin;')
    w('insert into public.qh_universes (id, sort_order, title, subtitle, theme, map) values ('
      f'{q(uid)}, {int(universe.get("sort_order", 0))}, {qj(universe["title"])}, {qj(universe.get("subtitle", {}))}, '
      f'{qj(universe.get("theme", {}))}, {qj(universe_map or {})})')
    w('on conflict (id) do update set sort_order = excluded.sort_order, title = excluded.title, '
      'subtitle = excluded.subtitle, theme = excluded.theme, map = excluded.map, is_active = true;')
    for n, c in sorted(chapters.items()):
        w('insert into public.qh_chapters (universe_id, number, title, subtitle, map) values ('
          f'{q(uid)}, {n}, {qj(c["title"])}, {qj(c.get("subtitle", {}))}, {qj(c["map"])})')
        w('on conflict (universe_id, number) do update set title = excluded.title, subtitle = excluded.subtitle, '
          'map = excluded.map, is_active = true;')
    chapter_ref = "(select c.id from public.qh_chapters c where c.universe_id = {u} and c.number = {n})"
    level_ref = ('(select l.id from public.qh_levels l join public.qh_chapters c on c.id = l.chapter_id '
                 'where c.universe_id = {u} and c.number = {c} and l.number = {l})')
    for (cn, ln), lv in sorted(levels.items()):
        w('insert into public.qh_levels (chapter_id, number, title, pass_ajr, energy_cost) values ('
          f'{chapter_ref.format(u=q(uid), n=cn)}, {ln}, {qj(lv["title"])}, {qn(lv["pass_ajr"])}, {lv["energy_cost"]})')
        w('on conflict (chapter_id, number) do update set title = excluded.title, pass_ajr = excluded.pass_ajr, '
          'energy_cost = excluded.energy_cost, is_active = true;')
        ref = level_ref.format(u=q(uid), c=cn, l=ln)
        for pos, qu in sorted(lv['questions'].items()):
            w('insert into public.qh_questions (level_id, position, prompt, prompt_after, arabic_text, transliteration, '
              'audio_url, options, correct_option, explanation, ajr) values ('
              f'{ref}, {pos}, {qj(qu["prompt"])}, {qj(qu["prompt_after"]) if qu["prompt_after"] else "null"}, '
              f'{q(qu["arabic_text"]) if qu["arabic_text"] else "null"}, '
              f'{q(qu["transliteration"]) if qu["transliteration"] else "null"}, '
              f'{q(qu["audio_url"]) if qu["audio_url"] else "null"}, {qj(qu["options"])}, {qu["correct"]}, '
              f'{qj(qu["explanation"]) if qu["explanation"] else "null"}, {qu["ajr"]})')
            w('on conflict (level_id, position) do update set prompt = excluded.prompt, '
              'prompt_after = excluded.prompt_after, arabic_text = excluded.arabic_text, '
              'transliteration = excluded.transliteration, audio_url = excluded.audio_url, '
              'options = excluded.options, correct_option = excluded.correct_option, '
              'explanation = excluded.explanation, ajr = excluded.ajr, is_active = true;')
        positions = ', '.join(str(p) for p in sorted(lv['questions'])) or 'null'
        w(f'update public.qh_questions set is_active = false where level_id = {ref} '
          f'and position not in ({positions}) and is_active;')
    w('commit;')
    sql = '\n'.join(out) + '\n'
    if args.out:
        with open(args.out, 'w', encoding='utf-8') as f:
            f.write(sql)
        print(f'wrote {args.out}', file=sys.stderr)
    else:
        sys.stdout.write(sql)


if __name__ == '__main__':
    main()
