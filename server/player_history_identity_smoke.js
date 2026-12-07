"use strict";

const assert = require("assert");
const { renderLeaderboardSite } = require("./leaderboard_site");

function run(id, player, profileId, endedUnix, score = 0) {
  return {
    id,
    player,
    profileId,
    profileKey: profileId,
    endedUnix,
    score,
    phase: 1,
    version: "2.1.8",
    result: "Derrota",
    manifestation: "Eletrica",
    spectrum: "Prismatico",
    durationSeconds: 90,
    rankEligible: score > 0,
    cards: [],
    bossDetail: [],
    damageThreats: []
  };
}

const oldRun = run("mano-old", "Mano_CHAN", "device-old", 100, 250);
const middleRun = run("mano-middle", "mano chan", "profile-middle", 200, 400);
const todayRun = run("mano-today", "MANO-CHAN", "device-new", 300, 0);
const otherRun = run("other-run", "Outro", "device-other", 400, 999);
const leoOldRun = run("leo-old", "LEO XIV", "leo-device-old", 250, 500);
const leoNewRun = run("leo-new", "LEÃO XIV", "leo-device-new", 350, 600);
const snapshot = {
  runs: [oldRun, middleRun, otherRun, leoOldRun, leoNewRun],
  auditedRuns: [oldRun, middleRun, todayRun, otherRun, leoOldRun, leoNewRun],
  downloads: [],
  observatory: {}
};

const profile = renderLeaderboardSite({ pathname: "/leaderboard/player/device-old", snapshot });
assert(profile.includes("mano-old"), "the requested identity history must remain visible");
assert(profile.includes("mano-middle"), "same operator name from another profile must be consolidated");
assert(profile.includes("mano-today"), "recent audited run must be visible even when it is not ranked");
assert(!profile.includes("other-run"), "another operator must not be merged");
assert(profile.includes("3 identidades tecnicas"), "the consolidation must be explicit to the player");
assert(profile.includes("3 runs registradas"), "the consolidated total must include every preserved run");

const recentReport = renderLeaderboardSite({ pathname: "/leaderboard/run/mano-today", snapshot });
assert(recentReport.includes("MANO-CHAN"), "an audited run linked from the profile must have a detail page");
assert(!recentReport.includes("Partida nao encontrada"), "the detail link must not lead to a missing page");

const ranking = renderLeaderboardSite({ pathname: "/leaderboard/rankings", snapshot });
assert(!ranking.includes("3 identidades tecnicas"), "profile consolidation must not change ranking aggregation");
assert.equal((ranking.match(/<td><a href="\/leaderboard\/player\/(?:device-old|profile-middle)">/g) || []).length, 1, "the ranking must show Mano only once");
assert.equal((ranking.match(/<td><a href="\/leaderboard\/player\/leo-device-(?:old|new)">/g) || []).length, 1, "the ranking must show LEÃO XIV only once");
assert(ranking.includes(">LEÃO XIV</a>"), "the public panel must use the requested accented name");
assert(ranking.includes(">3</b> operadores com mérito"), "the operator total must use consolidated identities");

const leoProfile = renderLeaderboardSite({ pathname: "/leaderboard/player/leo-device-old", snapshot });
assert(leoProfile.includes("leo-old") && leoProfile.includes("leo-new"), "LEO XIV and LEÃO XIV must share one preserved history");
assert(leoProfile.includes("<h2>LEÃO XIV</h2>"), "the dossier must display the canonical accented name");

console.log("PLAYER_HISTORY_IDENTITY_OK consolidated=3 audited_report=true ranking_deduplicated=true leo_name_migrated=true");
