/// V3.13g rewrote these four profile log lines to drop the partner's name and
/// id and to log errors by kind only. The per-phase "no new log call" guards
/// see them as changed lines; they carry no personal data
/// (test/v3/v3_log_privacy_test.dart guards that).
const Set<String> kV3_13gRewrittenLogLines = {
  "lib/features/profile/partner_profile_controller.dart: debugPrint('[PartnerProfile] Partner profile updated: cleared a stale cache.');",
  r"lib/features/profile/partner_profile_controller.dart: debugPrint('[PartnerProfile] Error fetching partner from Supabase home_members: ${e.runtimeType}');",
  r"lib/features/profile/user_profile_controller.dart: debugPrint('[UserProfile] Error fetching cloud user: ${e.runtimeType}');",
  r"lib/features/profile/user_profile_controller.dart: debugPrint('[UserProfile] Error updating user attributes in Supabase: ${e.runtimeType}');",
};
