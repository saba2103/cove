# The one place for Cove's web address (V3.21n, Saba 14 Dec 2026: alpha uses
# covepro.vercel.app; a real domain later means changing this line and
# rebuilding web and the APK). Sourced by build.sh, tool/web_smoke.sh and
# tool/check_app_links_manifest.sh. The APK command in
# product/APP_LINKS_SETUP.md uses the same address.
#
# A build that sets COVE_WEB_ORIGIN uses that value; COVE_WEB_ORIGIN= (set and
# empty) builds as alpha.11 and alpha.12 did: the QR is the six digits and the
# app has no https filter.
COVE_WEB_ORIGIN_DEFAULT="https://covepro.vercel.app"
COVE_WEB_ORIGIN="${COVE_WEB_ORIGIN-$COVE_WEB_ORIGIN_DEFAULT}"
