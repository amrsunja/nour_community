part of 'server_exception.dart';

/// Stable, language-agnostic identifiers for API/datasource error messages.
///
/// Datasources throw these instead of hardcoded strings; the actual localized
/// text is resolved at the presentation seam in [ServerFailure.toMessage].
enum ApiErrorKey {
  // Auth
  authAnonymousFailed,
  authStartFailed,
  authCheckEmailFailed,
  authCodeVerificationFailed,
  authSignInCancelled,
  authMissingGoogleToken,
  authGoogleFailed,
  authMissingAppleToken,
  authAppleFailed,
  authDeleteFailed,
  userNotAuthenticated,

  // Profile
  profileAvatarUploadFailed,
  profileAvatarDeleteFailed,
  profileInvalid,
  profileLoadFailed,
  profileUpdatePracticeTimeFailed,
  profileUpdateLevelFailed,
  profileUpdateNameFailed,
  profileUpdateGenderFailed,
  profileUpdateOnboardingScreenFailed,
  profileCompleteOnboardingFailed,

  // Reward
  rewardStreakLoadFailed,
  rewardClaimFailed,

  // Quiz
  quizUnexpectedGetResponse,
  quizLoadFailed,
  quizUnexpectedSubmitResponse,
  quizSubmitFailed,

  // Zakat
  zakatPricesUnavailable,

  // Favorites
  favoritesAyahsLoadFailed,
  favoritesAdhkarsLoadFailed,
  favoritesDuasLoadFailed,
  favoritesHadithsLoadFailed,
  favoritesProjectsLoadFailed,

  // Dua
  duaLoadFailed,
  duaProgressLoadFailed,
  duaProgressSaveFailed,
  duaAjrAwardFailed,
  duaLikedLoadFailed,
  duaLikeFailed,
  duaUnlikeFailed,

  // Statistics
  statisticsLoadFailed,

  // Adhkar
  adhkarCategoriesLoadFailed,
  adhkarSubcategoriesLoadFailed,
  adhkarsLoadFailed,

  // Dhikr
  dhikrsLoadFailed,
  dhikrProgressLoadFailed,
  dhikrAjrLoadFailed,
  dhikrProgressSaveFailed,

  // Hadith
  hadithCollectionsLoadFailed,
  hadithsLoadFailed,
  hadithProgressLoadFailed,
  hadithProgressSaveFailed,
  hadithLikedLoadFailed,
  hadithLikeFailed,
  hadithUnlikeFailed,

  // Impact
  impactCategoriesLoadFailed,
  impactProjectsLoadFailed,
  impactProjectLoadFailed,
  impactAddFavoriteFailed,
  impactRemoveFavoriteFailed,

  // Quran
  quranProgressLoadFailed,
  quranProgressSaveFailed,
  quranLikedAyahsLoadFailed,
  quranAyahAjrAwardFailed,
  quranLikeAyahFailed,
  quranTransliterationLoadFailed,
  quranTafsirLoadFailed,
  quranUnlikeAyahFailed,

  // Payments
  paymentIntentFailed,
  paymentSheetFailed,
  paymentCancelled,
  paymentHistoryLoadFailed,
  paymentProjectTransactionsLoadFailed,
  paymentAmountTooSmall,
  paymentAmountTooLarge,
  paymentProjectInactive,
  paymentNotZakatEligible,
  paymentSubscriptionFailed,
  paymentSubscriptionsLoadFailed,
  paymentSubscriptionCancelFailed,
  paymentConfirmationTimeout,

  // Admin
  adminAnalyticsLoadFailed,
  adminPayoutsLoadFailed,
  adminPayoutCreateFailed,
  adminPayoutUpdateFailed,
  adminPayoutDeleteFailed,
  adminPayoutProofUploadFailed,
  adminTransactionsLoadFailed,

  // Mosques
  mosqueLoadFailed,
  mosqueSaveFailed,
  mosqueSearchFailed,
  mosqueRegisterFailed,
  mosqueRegisterIsWorshipper,
  mosqueRegisterAnonymous,
  mosqueRegisterInvalidSiren,
  mosqueRegisterInvalidRna,
  mosqueRegisterInvalidRegistrationNumber,
  mosqueRegisterDuplicate,
  mosquePostLimitReached,
  mosqueBroadcastQuotaExceeded,
  mosqueNotApproved,
  pushRegisterFailed,
  mosqueCampaignLimitReached,
  mosqueCampaignClosed,
  mosqueFrequencyNotAllowed,
  mosqueDonationsDisabled,
  mosqueReceiptsNotAllowed,
  mosqueReceiptNoDonations,
  mosqueReceiptFailed,
  // Tax receipts — multi-country (docs/TAX_RECEIPTS_MULTI_COUNTRY.md)
  mosqueTaxRegimeUnsupported,
  mosqueTaxRegimeNotReceiptBased,
  mosqueTaxLegalIdMissing,
  mosqueTaxLegalIdInvalid,
  mosqueTaxLegalDataMissing,
  mosqueTaxSignatoryMissing,
  mosqueTaxIssuerIncomplete,
  mosqueTaxDonorIncomplete,
  mosqueTaxYearNotClosed,
  mosqueTaxBelowThreshold,
  mosqueTaxMixedCurrencies,
  mosqueTaxDeclarationFailed,
  mosqueTaxProfileSaveFailed,
  mosqueSignatureUploadFailed,
  mosqueStripeFailed,
  mosqueDonationsNotVerified,

  // Premium (docs/v2_premium/03 §7.2)
  purchasePending,
  alreadySubscribed,
  purchaseOwnedByOtherAccount,
  storeUnavailable,
  purchasesNotAllowed,
  purchaseFailed,
  accountRequired,
  storeSyncFailed,
  premiumStatusLoadFailed,
  offeringsLoadFailed,

  // Family (docs/v2_premium/05 §12)
  inviteInvalid,
  inviteExpired,
  familyFull,
  familyInactive,
  alreadyInFamily,
  alreadyMember,
  cannotJoinOwnFamily,
  familyJoinLimit,
  tooManyAttempts,
  tooManyInvites,
  notFamilyOwner,
  notFamilyMember,
  ownerCannotLeave,
  familyGoalLimit,
  familyGoalDuplicate,
  familyGoalInvalid,
  ramadanNotActive,
  familyInvalidName,
  familyLoadFailed,
  familyActionFailed,

  // Dua Wall (Devis AD202610-12)
  premiumRequired,
  duaDailyLimit,
  duaInvalidLength,
  duaNotFound,
  cannotAmeenOwnDua,
  cannotReportOwnDua,
  duaWallLoadFailed,
  duaWallActionFailed,

  // Quiz History (Devis AD202610-13)
  qhDisabled,
  qhNotFound,
  qhLevelLocked,
  qhNoEnergy,
  qhAttemptClosed,
  qhLoadFailed,
  qhActionFailed,

  // Legal acceptance (onboarding profile type)
  legalAcceptFailed,
}
