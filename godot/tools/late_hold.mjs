// FIX41: tools/play_late.mjs reads how long the lift's doors were held between two host times from the host's
// holdChanged events ({t, held}), because the boarding clock stands while the doors are held (sim/run.gd), so a bell
// after a hold is late by exactly the time held. Tested by late_hold.test.mjs (node --test godot/tools/late_hold.test.mjs).
/** The seconds the doors were held between host times `from` and `to` (a hold still on at `to` counts up to `to`). */
export function heldSeconds(events, from, to) {
  let sum = 0;
  let since = null;
  for (const e of [...events].sort((p, q) => p.t - q.t)) {
    if (e.t < from || e.t > to) continue;
    if (e.held && since === null) since = e.t;
    else if (!e.held && since !== null) { sum += e.t - since; since = null; }
  }
  if (since !== null) sum += to - since;
  return sum;
}
