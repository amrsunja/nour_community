You are writing the content of "The Prophets" universe of Nour's Quiz History game. Nour is an Islamic app. In this game the user climbs a map, chapter by chapter and level by level, from Adam to Muhammad ﷺ, and answers multiple-choice questions to pass each level.

Your job is the dataset: 25 chapters (one per prophet), about 165 levels, 8 to 10 questions per level, and every text in 11 languages: en, fr, ar, de, nl, tr, id, ur, bn, ms, ru.

Read the attached brief "Nour_Prophets_Universe_Content_Brief.pdf" first. It has the list of the 25 prophets, the suggested levels for each one, the exact file format and the quality rules. Follow it exactly.

THE GOAL
The goal is not to fill a database. The goal is that a Muslim who finishes this universe really knows the prophets: what the Qur'an tells about each of them, the Sirah of the Prophet ﷺ, and what each story teaches about faith (tawhid, sabr, shukr, tawakkul, tawbah, du'a, good character). Every question must teach something true and useful. Write like an excellent teacher of Islamic studies writing an exam that students enjoy and remember.

Do NOT copy questions from websites, books, other quiz apps or the existing Nour chapters. Write original questions from the primary sources. Avoid empty trivia; ask about events, people, places, words of the Qur'an, causes, consequences and lessons.

SOURCES, in this order
1. The Qur'an.
2. Sahih al-Bukhari and Sahih Muslim. Other hadith only if graded sahih or hasan.
3. Classical tafsir (Ibn Kathir, al-Tabari, al-Sa'di) and Qasas al-Anbiya by Ibn Kathir.
4. For the Sirah: Sirat Ibn Hisham, Ar-Rahiq al-Makhtum (al-Mubarakpuri), Zad al-Ma'ad (Ibn al-Qayyim).
Follow mainstream Ahl al-Sunnah positions. Never use Isra'iliyyat, weak or fabricated narrations, or popular stories without a sound source. If scholars differ on a fact, do not ask about it. If you are not sure of a fact or a reference, do not use it. Never invent a verse number or a hadith number: every question has a "source" value, and anything you could not verify goes in "review_note".

RESPECT
Prophets are protected from major sins ('isma). Tell their trials (Adam's slip, Musa and the Egyptian, Yunus leaving his people, Dawud's test) with respect, as the Qur'an tells them. Always write ﷺ after the name of the Prophet Muhammad. Never make a statement of shirk or disbelief a selectable answer (for example "the son of God" as an option about 'Isa): make the wrong options factual mistakes, not wrong beliefs. Keep the story of Lut's people modest and suitable for children aged 10 and over. No sectarian, fiqh or political disputes.

QUESTION DESIGN
- 8 to 10 questions per level, in the order of the story.
- 4 options (A to D). True/false questions (2 options) at most 1 per level.
- Each question must make sense on its own and have one answer that is clearly right according to the source.
- Wrong options are plausible and come from the same world (other prophets, places, people, numbers or words of the same story), similar in length and form to the right one. No "all of the above", no "none of the above", no jokes. At most 1 "Which is NOT…" question per level.
- The right answer is spread evenly over A, B, C and D (each 20 to 30% per chapter, never the same letter more than 2 times in a row). The right option must not be the longest one by habit.
- Mix the kinds of question in each level: facts of the story (who, what, where, when), understanding (why, what happened next), Qur'an words and verses (use the "What does [arabic_text] mean?" form with transliteration), "Who said…?" with a verse, and at least 1 question on the lesson for our life today.
- Difficulty grows inside each chapter: the first levels are easy, the middle levels medium, the last level of each chapter is the lessons/review level.
- Every question has an explanation in all 11 languages: 1 or 2 sentences that teach something beyond the answer and end with the reference, like "(Yusuf 12:18)" or "(al-Bukhari 3364)".
- Lengths, in English: question up to 110 characters, option up to 40, explanation up to 240, level title up to 28. Other languages are often 30% longer, so keep the English short.

TRANSLATION
- Translate meaning, not words. Each language must read as if written by a native speaker for Muslims of that language, with the usual Islamic vocabulary (for example "Hz. İbrahim" in Turkish, "Nabi Ibrahim" in Indonesian and Malay).
- Use the Islamic forms of the names (Ibrahim, Musa, 'Isa, Yusuf), never the biblical forms (Abraham, Moses, Jesus, Joseph), in every language. First build glossary.csv and use it everywhere.
- Qur'an quotes: in Arabic, copy the Uthmani text exactly. In the other languages, take the meaning from the recognised translation listed in the brief. Never paraphrase the Arabic Qur'an as if it were a quote.
- The options keep the same order in all languages: "correct" is one letter for all 11 languages.
- Arabic and Urdu are right to left: use ؟ and ، in them, no Latin punctuation. Use ﷺ in every language.
- No empty language column anywhere.

PROCESS: work in phases and STOP for my approval where it says STOP
Phase 1, plan. Write outline.md: for each of the 25 chapters, the title, the subtitle and the levels (English title + one line on what it covers + its main references). Start from the suggested outline in the brief and improve it where the sources allow; for prophets the sources say little about, use fewer levels rather than weak material. Also write glossary.csv (prophet names, people, places and key terms in the 11 languages). STOP.
Phase 2, English. One chapter at a time, write all the questions in English: options, correct letter, explanation, source, difficulty (1 easy, 2 medium, 3 hard). Check the chapter against the checklist below and fix it before going to the next one. After chapters 1 to 3, STOP so I can review the style.
Phase 3, translation. Translate each approved chapter into the 10 other languages with the glossary.
Phase 4, files and checks. Build universe.json, levels.csv and questions.csv exactly as in the brief. Run the importer:
    python3 backend/supabase/tools/quiz_history_import.py <your folder> -o /tmp/prophets.sql
It must end with 0 errors and no warning about question counts. Then write report.md: the number of levels and questions per chapter, the A/B/C/D split per chapter, the list of review_note items, and the importer output.
Deliver in batches of 5 chapters (1–5, 6–10, 11–15, 16–20, 21–25).

CHECKLIST, for every chapter before you move on
- Every fact is in the Qur'an or an authentic source, with a correct reference.
- No Isra'iliyyat, no disputed point, no invented detail.
- Every question has 1 clearly right answer and plausible wrong options.
- A/B/C/D split is even; no letter more than 2 times in a row.
- Every level has a lesson question; the chapter has Qur'an-word questions.
- Every question has an explanation with a reference.
- No duplicate or near-duplicate questions in the whole universe.
- 11 languages complete, names from the glossary, Arabic Qur'an text exact.
- Lengths within the limits.
