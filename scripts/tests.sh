#!/usr/bin/env bash
# Runs every automatic test (Flutter app, rules package, Cloud Functions),
# then lists the manual acceptance scenarios.
# Usage: scripts/tests.sh [--rules] [--securite]
#   --rules    : Firestore rules on the emulator
#   --securite : end-to-end cheating simulation (420 attacks) on the emulator
cd "$(dirname "$0")/.."
export PATH="$HOME/development/flutter/bin:$PATH"

status=0
step() { echo; echo "== $1 =="; shift; "$@" || { echo "!! échec : $*"; status=1; }; }

step "Analyse Flutter" flutter analyze
step "Tests Flutter" flutter test
step "Règles du jeu (farkle_rules)" bash -c 'cd packages/farkle_rules && dart test'
step "Cloud Functions" bash -c 'source ~/.nvm/nvm.sh >/dev/null && nvm use 22 >/dev/null && cd functions && npm test'

if [[ " $* " == *" --rules "* ]]; then
  step "Règles Firestore (émulateur)" bash -c 'source ~/.nvm/nvm.sh >/dev/null && nvm use 22 >/dev/null && JAVA_HOME=/opt/android-studio/jbr PATH=/opt/android-studio/jbr/bin:$PATH npx firebase emulators:exec --only firestore,database --project demo-farkle "node firestore-tests/rules.test.js && node firestore-tests/database.rules.test.js"'
fi

if [[ " $* " == *" --securite "* ]]; then
  step "Simulation de sécurité (émulateur)" bash -c 'source ~/.nvm/nvm.sh >/dev/null && nvm use 22 >/dev/null && (cd functions && npm run build >/dev/null) && JAVA_HOME=/opt/android-studio/jbr PATH=/opt/android-studio/jbr/bin:$PATH npx firebase emulators:exec --config tools/simulation/firebase.security.json --only auth,firestore,functions,database --project farkle-bb20d "EMU_AUTH_PORT=9199 EMU_FIRESTORE_PORT=8180 EMU_FUNCTIONS_PORT=5101 EMU_DATABASE_PORT=9100 node tools/simulation/security_sim.mjs" > /tmp/farkle-securite.log 2>&1; s=$?; tail -5 /tmp/farkle-securite.log; exit $s'
fi

echo
echo "== Scénarios à vérifier à la main (docs/tests/ACCEPTATION.md) =="
grep -E '^\| A-[0-9]+ .*Manuel' docs/tests/ACCEPTATION.md \
  | awk -F'|' '{gsub(/^ +| +$/,"",$2); gsub(/^ +| +$/,"",$3); printf "  [ ] %s %s\n", $2, $3}'
echo
[ "$status" -eq 0 ] && echo "Tous les tests automatiques passent." || echo "Des tests ont échoué."
exit "$status"
