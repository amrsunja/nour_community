-- =============================================================================
-- Quiz History: new ajr source
-- Why: signed quote Devis AD202610-13 §2.1 ("L'ajr du Quiz Histoire compte dans
--      l'ajr global de l'utilisateur"). Enum additions must live in their own
--      migration (they can't be used in the transaction that adds them), see
--      docs/v2_premium/01_CONVENTIONS.md §2.1.
--
-- Additive only: old app versions never read this value.
-- =============================================================================

alter type public.ajr_source add value if not exists 'quiz_history';
