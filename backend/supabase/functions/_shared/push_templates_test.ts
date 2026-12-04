// deno test backend/supabase/functions/_shared/push_templates_test.ts
import { assert, assertEquals, assertExists } from "https://deno.land/std@0.224.0/assert/mod.ts";
import {
  FALLBACK_MEMBER,
  FALLBACK_OWNER,
  GOAL_KINDS,
  GOAL_LABELS,
  LANGS,
  render,
  TEMPLATE_KEYS,
  TEMPLATES,
  toLang,
} from "./push_templates.ts";

const placeholders = (s: string): string[] => [...s.matchAll(/\{(\w+)\}/g)].map((m) => m[1]).sort();

Deno.test("every template has every language with the English placeholders", () => {
  for (const key of TEMPLATE_KEYS) {
    const en = TEMPLATES[key].en;
    for (const lang of LANGS) {
      const msg = TEMPLATES[key][lang];
      assertExists(msg, `${key}.${lang} is missing`);
      assert(msg.title.trim().length > 0, `${key}.${lang}.title is empty`);
      assert(msg.body.trim().length > 0, `${key}.${lang}.body is empty`);
      assertEquals(placeholders(msg.title), placeholders(en.title), `${key}.${lang}.title placeholders`);
      assertEquals(placeholders(msg.body), placeholders(en.body), `${key}.${lang}.body placeholders`);
    }
  }
});

Deno.test("every goal label and fallback has every language", () => {
  for (const kind of GOAL_KINDS) {
    for (const lang of LANGS) {
      const label = GOAL_LABELS[kind][lang];
      assertExists(label, `GOAL_LABELS.${kind}.${lang} is missing`);
      assert(label.trim().length > 0, `GOAL_LABELS.${kind}.${lang} is empty`);
      assertEquals(placeholders(label), [], `GOAL_LABELS.${kind}.${lang} must not contain placeholders`);
    }
  }
  for (const lang of LANGS) {
    assert((FALLBACK_MEMBER[lang] ?? "").trim().length > 0, `FALLBACK_MEMBER.${lang} is missing`);
    assert((FALLBACK_OWNER[lang] ?? "").trim().length > 0, `FALLBACK_OWNER.${lang} is missing`);
  }
});

Deno.test("render fills every placeholder in every language", () => {
  const params = { name: "Amina", owner_name: "Yusuf", kind: "family_quran", pct: 50, target: 300 };
  for (const key of TEMPLATE_KEYS) {
    for (const lang of LANGS) {
      const msg = render(key, lang, params);
      assertExists(msg, `${key}.${lang} rendered null`);
      assertEquals(placeholders(msg.title), [], `${key}.${lang}.title left a placeholder`);
      assertEquals(placeholders(msg.body), [], `${key}.${lang}.body left a placeholder`);
      const en = TEMPLATES[key].en.body;
      if (en.includes("{name}")) assert(msg.body.includes("Amina"), `${key}.${lang} missing name`);
      if (en.includes("{owner_name}")) assert(msg.body.includes("Yusuf"), `${key}.${lang} missing owner name`);
      if (en.includes("{goal}")) {
        assert(msg.body.includes(GOAL_LABELS.family_quran[lang]!), `${key}.${lang} missing goal label`);
      }
      if (en.includes("{pct}")) assert(msg.body.includes("50"), `${key}.${lang} missing pct`);
      if (en.includes("{target}")) assert(msg.body.includes("300"), `${key}.${lang} missing target`);
    }
  }
});

Deno.test("render fills the name", () => {
  assertEquals(render("family_member_joined", "en", { name: "Amina" }), {
    title: "Your family is growing",
    body: "Amina joined your family 🎉",
  });
  assertEquals(render("family_member_left", "fr", { name: "Amina" })?.body, "Amina a quitté votre famille");
});

Deno.test("render falls back to localized member / owner names", () => {
  for (const lang of LANGS) {
    const joined = render("family_member_joined", lang, {});
    assertExists(joined);
    assert(joined.body.includes(FALLBACK_MEMBER[lang]!), `${lang}: member fallback not used`);

    const emptyName = render("family_member_left", lang, { name: "" });
    assertExists(emptyName);
    assert(emptyName.body.includes(FALLBACK_MEMBER[lang]!), `${lang}: empty name should fall back`);

    const dissolved = render("family_dissolved", lang, { owner_name: null });
    assertExists(dissolved);
    assert(dissolved.body.includes(FALLBACK_OWNER[lang]!), `${lang}: owner fallback not used`);
  }
});

Deno.test("render falls back to English for a missing language and returns null for unknown templates", () => {
  // deno-lint-ignore no-explicit-any
  const msg = render("family_member_joined", "xx" as any, { name: "Amina" });
  assertEquals(msg?.body, "Amina joined your family 🎉");
  assertEquals(render("does_not_exist", "en", {}), null);
});

Deno.test("toLang maps locales to supported languages", () => {
  assertEquals(toLang("fr-FR"), "fr");
  assertEquals(toLang("ar_SA"), "ar");
  assertEquals(toLang("UR"), "ur");
  assertEquals(toLang("es"), "en");
  assertEquals(toLang(null), "en");
  assertEquals(toLang(undefined), "en");
});
