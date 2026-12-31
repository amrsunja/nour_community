// =============================================================================
// Localized push templates for the push outbox (docs/v2_premium/05 §10).
// -----------------------------------------------------------------------------
// One entry per `push_outbox.template`, in the 11 app languages. Params:
//   {name}        member display name     (fallback: FALLBACK_MEMBER)
//   {owner_name}  family owner name       (fallback: FALLBACK_OWNER)
//   {goal}        localized goal label    (from params.kind via GOAL_LABELS)
//   {pct}         milestone percentage
//   {target}      goal target
// Missing language → English. Keep strings short (lock-screen friendly).
// =============================================================================

export const LANGS = ["en", "fr", "ar", "de", "nl", "tr", "id", "ur", "bn", "ms", "ru"] as const;
export type Lang = typeof LANGS[number];

export type TemplateKey =
  | "family_member_joined"
  | "family_member_left"
  | "family_removed"
  | "family_dissolved"
  | "family_premium_ended"
  | "family_billing_issue"
  | "family_goal_started"
  | "family_goal_milestone"
  | "dua_ameen";

export const TEMPLATE_KEYS: TemplateKey[] = [
  "family_member_joined",
  "family_member_left",
  "family_removed",
  "family_dissolved",
  "family_premium_ended",
  "family_billing_issue",
  "family_goal_started",
  "family_goal_milestone",
  "dua_ameen",
];

export const GOAL_KINDS = [
  "family_dhikr",
  "family_quiz",
  "family_daily_dua",
  "family_quran",
  "family_ramadan",
] as const;

type Msg = { title: string; body: string };

export const TEMPLATES: Record<TemplateKey, Partial<Record<Lang, Msg>> & { en: Msg }> = {
  family_member_joined: {
    en: { title: "Your family is growing", body: "{name} joined your family 🎉" },
    fr: { title: "Votre famille s'agrandit", body: "{name} a rejoint votre famille 🎉" },
    ar: { title: "عائلتك تكبر", body: "انضم {name} إلى عائلتك 🎉" },
    de: { title: "Deine Familie wächst", body: "{name} ist deiner Familie beigetreten 🎉" },
    nl: { title: "Je familie groeit", body: "{name} is lid geworden van je familie 🎉" },
    tr: { title: "Aileniz büyüyor", body: "{name} ailenize katıldı 🎉" },
    id: { title: "Keluargamu bertambah", body: "{name} bergabung dengan keluargamu 🎉" },
    ur: { title: "آپ کی فیملی بڑھ رہی ہے", body: "{name} آپ کی فیملی میں شامل ہوئے 🎉" },
    bn: { title: "আপনার পরিবার বড় হচ্ছে", body: "{name} আপনার পরিবারে যোগ দিয়েছেন 🎉" },
    ms: { title: "Keluarga anda semakin besar", body: "{name} telah menyertai keluarga anda 🎉" },
    ru: { title: "Ваша семья растёт", body: "{name} присоединяется к вашей семье 🎉" },
  },
  family_member_left: {
    en: { title: "Family update", body: "{name} left your family" },
    fr: { title: "Actualité de la famille", body: "{name} a quitté votre famille" },
    ar: { title: "تحديث العائلة", body: "غادر {name} عائلتك" },
    de: { title: "Familien-Update", body: "{name} hat deine Familie verlassen" },
    nl: { title: "Familie-update", body: "{name} heeft je familie verlaten" },
    tr: { title: "Aile güncellemesi", body: "{name} ailenizden ayrıldı" },
    id: { title: "Kabar keluarga", body: "{name} keluar dari keluargamu" },
    ur: { title: "فیملی اپ ڈیٹ", body: "{name} نے آپ کی فیملی چھوڑ دی" },
    bn: { title: "পরিবারের আপডেট", body: "{name} আপনার পরিবার ছেড়ে গেছেন" },
    ms: { title: "Berita keluarga", body: "{name} telah keluar daripada keluarga anda" },
    ru: { title: "Новости семьи", body: "{name} покидает вашу семью" },
  },
  family_removed: {
    en: { title: "Family Pack", body: "You're no longer part of {owner_name}'s Family Pack" },
    fr: { title: "Pack Famille", body: "Vous ne faites plus partie du Pack Famille de {owner_name}" },
    ar: { title: "باقة العائلة", body: "لم تعد جزءًا من باقة عائلة {owner_name}" },
    de: { title: "Familienpaket", body: "Du bist nicht mehr Teil des Familienpakets von {owner_name}" },
    nl: { title: "Family Pack", body: "Je maakt geen deel meer uit van het Family Pack van {owner_name}" },
    tr: { title: "Aile Paketi", body: "{owner_name} ile paylaştığınız Aile Paketinin artık bir parçası değilsiniz" },
    id: { title: "Family Pack", body: "Kamu tidak lagi menjadi bagian dari Family Pack {owner_name}" },
    ur: { title: "Family Pack", body: "آپ اب {owner_name} کے Family Pack کا حصہ نہیں ہیں" },
    bn: { title: "ফ্যামিলি প্যাক", body: "আপনি আর {owner_name}-এর ফ্যামিলি প্যাকের অংশ নন" },
    ms: { title: "Family Pack", body: "Anda bukan lagi sebahagian daripada Family Pack {owner_name}" },
    ru: { title: "Семейный пакет", body: "Вы больше не участник Семейного пакета {owner_name}" },
  },
  family_dissolved: {
    en: { title: "Family Pack", body: "{owner_name}'s Family Pack has been closed" },
    fr: { title: "Pack Famille", body: "Le Pack Famille de {owner_name} a été fermé" },
    ar: { title: "باقة العائلة", body: "تم إغلاق باقة عائلة {owner_name}" },
    de: { title: "Familienpaket", body: "Das Familienpaket von {owner_name} wurde geschlossen" },
    nl: { title: "Family Pack", body: "Het Family Pack van {owner_name} is gesloten" },
    tr: { title: "Aile Paketi", body: "{owner_name} ile paylaştığınız Aile Paketi kapatıldı" },
    id: { title: "Family Pack", body: "Family Pack {owner_name} telah ditutup" },
    ur: { title: "Family Pack", body: "{owner_name} کا Family Pack بند کر دیا گیا ہے" },
    bn: { title: "ফ্যামিলি প্যাক", body: "{owner_name}-এর ফ্যামিলি প্যাক বন্ধ করা হয়েছে" },
    ms: { title: "Family Pack", body: "Family Pack {owner_name} telah ditutup" },
    ru: { title: "Семейный пакет", body: "Семейный пакет {owner_name} закрыт" },
  },
  family_premium_ended: {
    en: { title: "Family Pack", body: "{owner_name}'s Family Pack has ended" },
    fr: { title: "Pack Famille", body: "Le Pack Famille de {owner_name} a pris fin" },
    ar: { title: "باقة العائلة", body: "انتهت باقة عائلة {owner_name}" },
    de: { title: "Familienpaket", body: "Das Familienpaket von {owner_name} ist beendet" },
    nl: { title: "Family Pack", body: "Het Family Pack van {owner_name} is beëindigd" },
    tr: { title: "Aile Paketi", body: "{owner_name} ile paylaştığınız Aile Paketi sona erdi" },
    id: { title: "Family Pack", body: "Family Pack {owner_name} telah berakhir" },
    ur: { title: "Family Pack", body: "{owner_name} کا Family Pack ختم ہو گیا ہے" },
    bn: { title: "ফ্যামিলি প্যাক", body: "{owner_name}-এর ফ্যামিলি প্যাক শেষ হয়েছে" },
    ms: { title: "Family Pack", body: "Family Pack {owner_name} telah tamat" },
    ru: { title: "Семейный пакет", body: "Семейный пакет {owner_name} завершён" },
  },
  family_billing_issue: {
    en: { title: "Payment issue", body: "Update your payment method to keep Premium for your family" },
    fr: { title: "Problème de paiement", body: "Mettez à jour votre moyen de paiement pour garder Premium pour votre famille" },
    ar: { title: "مشكلة في الدفع", body: "حدّث طريقة الدفع للاحتفاظ ببريميوم لعائلتك" },
    de: { title: "Zahlungsproblem", body: "Aktualisiere deine Zahlungsmethode, um Premium für deine Familie zu behalten" },
    nl: { title: "Betalingsprobleem", body: "Werk je betaalmethode bij om Premium voor je familie te behouden" },
    tr: { title: "Ödeme sorunu", body: "Aileniz için Premium'u korumak üzere ödeme yönteminizi güncelleyin" },
    id: { title: "Masalah pembayaran", body: "Perbarui metode pembayaranmu agar Premium keluargamu tetap aktif" },
    ur: { title: "ادائیگی کا مسئلہ", body: "فیملی کا Premium برقرار رکھنے کے لیے اپنی ادائیگی کا طریقہ اپ ڈیٹ کریں" },
    bn: { title: "পেমেন্ট সমস্যা", body: "আপনার পরিবারের প্রিমিয়াম চালু রাখতে পেমেন্ট পদ্ধতি আপডেট করুন" },
    ms: { title: "Masalah pembayaran", body: "Kemas kini kaedah pembayaran anda untuk mengekalkan Premium keluarga anda" },
    ru: { title: "Проблема с оплатой", body: "Обновите способ оплаты, чтобы сохранить Premium для семьи" },
  },
  family_goal_started: {
    en: { title: "New family goal", body: "{goal}: {target} together. Let's go 🌙" },
    fr: { title: "Nouvel objectif familial", body: "{goal} : {target} ensemble. C'est parti 🌙" },
    ar: { title: "هدف عائلي جديد", body: "{goal}: {target} معًا. هيا بنا 🌙" },
    de: { title: "Neues Familienziel", body: "{goal}: {target} gemeinsam. Los geht's 🌙" },
    nl: { title: "Nieuw familiedoel", body: "{goal}: samen {target}. Aan de slag 🌙" },
    tr: { title: "Yeni aile hedefi", body: "{goal}: birlikte {target}. Haydi 🌙" },
    id: { title: "Target keluarga baru", body: "{goal}: {target} bersama. Ayo mulai 🌙" },
    ur: { title: "نیا فیملی ہدف", body: "{goal}: مل کر {target}۔ چلیں شروع کریں 🌙" },
    bn: { title: "নতুন পারিবারিক লক্ষ্য", body: "{goal}: একসাথে {target}। চলুন শুরু করি 🌙" },
    ms: { title: "Matlamat keluarga baharu", body: "{goal}: {target} bersama. Ayuh 🌙" },
    ru: { title: "Новая семейная цель", body: "{goal}: {target} вместе. Вперёд 🌙" },
  },
  family_goal_milestone: {
    en: { title: "Family goal", body: "Your family reached {pct}% of the {goal} goal 🌙" },
    fr: { title: "Objectif familial", body: "Votre famille a atteint {pct} % de l'objectif {goal} 🌙" },
    ar: { title: "هدف العائلة", body: "بلغت عائلتك {pct}% من هدف {goal} 🌙" },
    de: { title: "Familienziel", body: "Deine Familie hat {pct} % des Ziels {goal} erreicht 🌙" },
    nl: { title: "Familiedoel", body: "Je familie heeft {pct}% van het doel {goal} bereikt 🌙" },
    tr: { title: "Aile hedefi", body: "Aileniz {goal} hedefinde %{pct} seviyesine ulaştı 🌙" },
    id: { title: "Target keluarga", body: "Keluargamu mencapai {pct}% dari target {goal} 🌙" },
    ur: { title: "فیملی ہدف", body: "آپ کی فیملی {goal} کے ہدف کا {pct}% مکمل کر چکی ہے 🌙" },
    bn: { title: "পারিবারিক লক্ষ্য", body: "আপনার পরিবার {goal} লক্ষ্যের {pct}% পূরণ করেছে 🌙" },
    ms: { title: "Matlamat keluarga", body: "Keluarga anda mencapai {pct}% matlamat {goal} 🌙" },
    ru: { title: "Семейная цель", body: "Ваша семья выполнила {pct}% цели «{goal}» 🌙" },
  },
  // Dua Wall: someone said Ameen to the recipient's dua (Devis AD202610-12).
  dua_ameen: {
    en: { title: "Ameen 🤲", body: "Someone just said Ameen to your dua" },
    fr: { title: "Ameen 🤲", body: "Quelqu'un vient de dire Ameen à votre dua" },
    ar: { title: "آمين 🤲", body: "قال أحدهم آمين على دعائك" },
    de: { title: "Amin 🤲", body: "Jemand hat gerade Amin zu deiner Dua gesagt" },
    nl: { title: "Amien 🤲", body: "Iemand zei net Amien op je dua" },
    tr: { title: "Amin 🤲", body: "Biri az önce duana Amin dedi" },
    id: { title: "Aamiin 🤲", body: "Seseorang baru saja mengaminkan doamu" },
    ur: { title: "آمین 🤲", body: "کسی نے ابھی آپ کی دعا پر آمین کہا" },
    bn: { title: "আমীন 🤲", body: "কেউ এইমাত্র আপনার দোয়ায় আমীন বলেছেন" },
    ms: { title: "Amin 🤲", body: "Seseorang baru sahaja mengaminkan doa anda" },
    ru: { title: "Амин 🤲", body: "Кто-то только что сказал Амин на вашу дуа" },
  },
};

export const GOAL_LABELS: Record<typeof GOAL_KINDS[number], Partial<Record<Lang, string>> & { en: string }> = {
  family_dhikr: {
    en: "family dhikr",
    fr: "dhikr en famille",
    ar: "الذكر العائلي",
    de: "Familien-Dhikr",
    nl: "familie-dhikr",
    tr: "aile zikri",
    id: "dzikir keluarga",
    ur: "فیملی ذکر",
    bn: "পারিবারিক যিকির",
    ms: "zikir keluarga",
    ru: "семейный зикр",
  },
  family_quiz: {
    en: "family quiz",
    fr: "quiz en famille",
    ar: "الاختبار العائلي",
    de: "Familien-Quiz",
    nl: "familiequiz",
    tr: "aile quizi",
    id: "kuis keluarga",
    ur: "فیملی کوئز",
    bn: "পারিবারিক কুইজ",
    ms: "kuiz keluarga",
    ru: "семейная викторина",
  },
  family_daily_dua: {
    en: "daily dua",
    fr: "doua du jour",
    ar: "دعاء اليوم",
    de: "Tägliche Dua",
    nl: "dagelijkse dua",
    tr: "günlük dua",
    id: "doa harian",
    ur: "روزانہ دعا",
    bn: "দৈনিক দোয়া",
    ms: "doa harian",
    ru: "дуа дня",
  },
  family_quran: {
    en: "Qur'an reading",
    fr: "lecture du Coran",
    ar: "قراءة القرآن",
    de: "Koran-Lesung",
    nl: "Koran lezen",
    tr: "Kur'an okuma",
    id: "membaca Al-Qur'an",
    ur: "قرآن کی تلاوت",
    bn: "কুরআন পাঠ",
    ms: "bacaan Al-Quran",
    ru: "чтение Корана",
  },
  family_ramadan: {
    en: "Ramadan",
    fr: "Ramadan",
    ar: "رمضان",
    de: "Ramadan",
    nl: "Ramadan",
    tr: "Ramazan",
    id: "Ramadhan",
    ur: "رمضان",
    bn: "রমজান",
    ms: "Ramadan",
    ru: "Рамадан",
  },
};

export const FALLBACK_MEMBER: Partial<Record<Lang, string>> & { en: string } = {
  en: "A member",
  fr: "Un membre",
  ar: "أحد الأعضاء",
  de: "Ein Mitglied",
  nl: "Een lid",
  tr: "Bir üye",
  id: "Seorang anggota",
  ur: "ایک رکن",
  bn: "একজন সদস্য",
  ms: "Seorang ahli",
  ru: "Участник",
};

export const FALLBACK_OWNER: Partial<Record<Lang, string>> & { en: string } = {
  en: "your family",
  fr: "votre famille",
  ar: "صاحب العائلة",
  de: "deiner Familie",
  nl: "je familie",
  tr: "Aile sahibi",
  id: "keluargamu",
  ur: "فیملی کے مالک",
  bn: "পরিবার প্রধান",
  ms: "keluarga anda",
  ru: "вашей семьи",
};

export function toLang(locale: string | null | undefined): Lang {
  const code = (locale ?? "").toLowerCase().split(/[-_]/)[0];
  return (LANGS as readonly string[]).includes(code) ? code as Lang : "en";
}

// deno-lint-ignore no-explicit-any
export function render(template: string, lang: Lang, params: Record<string, any>): Msg | null {
  const t = TEMPLATES[template as TemplateKey];
  if (!t) return null;
  const msg = t[lang] ?? t.en;
  const kind = params?.kind as typeof GOAL_KINDS[number] | undefined;
  const goal = kind && GOAL_LABELS[kind] ? GOAL_LABELS[kind][lang] ?? GOAL_LABELS[kind].en : "";
  const values: Record<string, string> = {
    name: typeof params?.name === "string" && params.name ? params.name : FALLBACK_MEMBER[lang] ?? FALLBACK_MEMBER.en,
    owner_name: typeof params?.owner_name === "string" && params.owner_name
      ? params.owner_name
      : FALLBACK_OWNER[lang] ?? FALLBACK_OWNER.en,
    goal,
    pct: params?.pct != null ? String(params.pct) : "",
    target: params?.target != null ? String(params.target) : "",
  };
  const fill = (s: string) => s.replace(/\{(\w+)\}/g, (_, k) => values[k] ?? "");
  return { title: fill(msg.title), body: fill(msg.body) };
}
