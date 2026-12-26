/// Account type being created when the user accepts the legal texts on the
/// profile-type screen. The server derives the accepted documents and the
/// version from it (`fn_accept_legal_terms`).
enum LegalContext {
  /// Terms of Use + Privacy Policy + explicit consent (GDPR art. 9) for
  /// religious-practice data.
  worshipper('worshipper'),

  /// Terms of Use + Privacy Policy + Mosque Partner Terms + DPA.
  mosque('mosque');

  const LegalContext(this.value);

  final String value;
}
