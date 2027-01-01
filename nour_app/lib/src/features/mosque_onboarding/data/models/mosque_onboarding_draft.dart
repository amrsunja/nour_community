import 'dart:convert';

import 'package:equatable/equatable.dart';
import 'package:nour/src/features/mosques/data/models/mosque_enums.dart';
import 'package:nour/src/features/mosques/data/models/mosque_model.dart';

/// Steps of the mosque-manager onboarding (Figma section "Onboarding mosquée").
/// Kept as an enum so [MosqueOnboardingDraft.step] survives reordering.
enum MosqueOnboardingStep {
  featureAnnouncements, // "Made for mosque announcements"
  featureFunds,         // "Raise funds the trusted way"
  featureCalendar,      // "A calendar that reflects your imam"
  country,
  language,
  register,             // FR: legal name / status / RNA / SIREN — abroad: legal name / registration number
  account,              // sign up / sign in
}

/// Local-only draft persisted while the mosque manager has NO session yet.
/// Cleared by [MosqueOnboardingLocalDatasource.clear] once the account exists
/// (or when the user logs into an existing profile of either type).
class MosqueOnboardingDraft extends Equatable {
  final MosqueOnboardingStep step;
  final String? countryCode;
  final String? language;
  final String? legalName;
  final MosqueLegalStatus? legalStatus;
  final String? rna;
  final String? siren;

  /// Official registration number of a mosque outside France (free format).
  final String? registrationNumber;

  const MosqueOnboardingDraft({
    this.step = MosqueOnboardingStep.featureAnnouncements,
    this.countryCode,
    this.language,
    this.legalName,
    this.legalStatus,
    this.rna,
    this.siren,
    this.registrationNumber,
  });

  static const empty = MosqueOnboardingDraft();

  /// The server decides (`fn_register_mosque`); this only picks the form.
  static const frenchRegistryCountry = MosqueModel.frenchRegistryCountry;

  static final _rnaRegex = RegExp(r'^W\d{9}$');
  static final _sirenRegex = RegExp(r'^\d{9}$');
  static final _registrationNumberRegex = RegExp(r'^[A-Za-z0-9][A-Za-z0-9 ./-]*$');
  static const registrationNumberMaxLength = 50;

  /// Null country = legacy draft from before the country step: France.
  bool get usesFrenchRegistry => (countryCode ?? frenchRegistryCountry).toUpperCase() == frenchRegistryCountry;

  bool get isRnaRequired => usesFrenchRegistry && legalStatus != MosqueLegalStatus.other;

  bool get isRegisterValid {
    if ((legalName ?? '').trim().length < 2) return false;
    if (!usesFrenchRegistry) return isValidRegistrationNumber(registrationNumber ?? '');
    if (legalStatus == null) return false;
    if (!isValidSiren(siren ?? '')) return false;
    if (isRnaRequired && !isValidRna(rna ?? '')) return false;
    return true;
  }

  /// 9 digits whose last one is the Luhn check digit (INSEE). Same rule as
  /// `public.fn_is_valid_siren`.
  static bool isValidSiren(String v) {
    final t = v.trim();
    if (!_sirenRegex.hasMatch(t)) return false;
    var sum = 0;
    for (var i = 0; i < 9; i++) {
      var d = t.codeUnitAt(i) - 48;
      if (i.isOdd) {
        d *= 2;
        if (d > 9) d -= 9;
      }
      sum += d;
    }
    return sum % 10 == 0;
  }

  static bool isValidRna(String v) => _rnaRegex.hasMatch(v.trim().toUpperCase());

  /// Trimmed, inner spaces collapsed: the value sent to the server.
  static String normalizeRegistrationNumber(String v) => v.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Same rule as `fn_register_mosque`: letters, digits, space . / -,
  /// at most 50 characters and at least 3 letters or digits.
  static bool isValidRegistrationNumber(String v) {
    final t = normalizeRegistrationNumber(v);
    if (t.length > registrationNumberMaxLength || !_registrationNumberRegex.hasMatch(t)) return false;
    return t.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').length >= 3;
  }

  MosqueOnboardingDraft copyWith({
    MosqueOnboardingStep? step,
    String? countryCode,
    String? language,
    String? legalName,
    MosqueLegalStatus? legalStatus,
    String? rna,
    String? siren,
    String? registrationNumber,
  }) {
    return MosqueOnboardingDraft(
      step: step ?? this.step,
      countryCode: countryCode ?? this.countryCode,
      language: language ?? this.language,
      legalName: legalName ?? this.legalName,
      legalStatus: legalStatus ?? this.legalStatus,
      rna: rna ?? this.rna,
      siren: siren ?? this.siren,
      registrationNumber: registrationNumber ?? this.registrationNumber,
    );
  }

  Map<String, dynamic> toJson() => {
        'step': step.name,
        'country_code': countryCode,
        'language': language,
        'legal_name': legalName,
        'legal_status': legalStatus?.dbValue,
        'rna': rna,
        'siren': siren,
        'registration_number': registrationNumber,
      };

  factory MosqueOnboardingDraft.fromJson(Map<String, dynamic> json) => MosqueOnboardingDraft(
        step: MosqueOnboardingStep.values.firstWhere(
          (e) => e.name == json['step'],
          orElse: () => MosqueOnboardingStep.featureAnnouncements,
        ),
        countryCode: json['country_code'] as String?,
        language: json['language'] as String?,
        legalName: json['legal_name'] as String?,
        legalStatus: json['legal_status'] == null ? null : MosqueLegalStatus.fromDb(json['legal_status'] as String?),
        rna: json['rna'] as String?,
        siren: json['siren'] as String?,
        registrationNumber: json['registration_number'] as String?,
      );

  String encode() => jsonEncode(toJson());

  static MosqueOnboardingDraft? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return MosqueOnboardingDraft.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  @override
  List<Object?> get props => [step, countryCode, language, legalName, legalStatus, rna, siren, registrationNumber];
}
