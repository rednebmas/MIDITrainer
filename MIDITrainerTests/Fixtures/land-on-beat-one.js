// Checks one rule while he improvises: on beat 1 of every bar he lands on the note written for that bar,
// in any octave. Everything else he plays is free. The section's notes give each bar's target: the first
// written note of the bar. `params.above`, if set, ignores keys below that MIDI number (his left hand).
//
// With the click off there is no beat 1 to judge, so the targets count when they come in order.

function barTargets(take) {
  var first = {};
  take.notes.forEach(function (note) {
    if (note.played && !note.grace && !(note.bar in first)) first[note.bar] = note;
  });
  return Object.keys(first).map(Number).sort(function (a, b) { return a - b; })
    .map(function (bar) { return first[bar]; });
}

function sameNote(hit, target) {
  return (hit.midi - target.midi) % 12 === 0;
}

function heard(take) {
  var above = (take.params && take.params.above) || 0;
  return take.played.filter(function (hit) { return hit.midi >= above; });
}

function landed(take, target, hits) {
  return hits.some(function (hit) {
    return sameNote(hit, target) && Math.abs(hit.beat - target.beat) * 60 / take.tempo <= take.window;
  });
}

function inOrder(targetList, hits) {
  var at = 0;
  return targetList.map(function (target) {
    for (var index = at; index < hits.length; index++) {
      if (sameNote(hits[index], target)) { at = index + 1; return true; }
    }
    return false;
  });
}

function verify(take) {
  var wanted = barTargets(take);
  var hits = heard(take);
  var ok = take.clickOn ? wanted.map(function (target) { return landed(take, target, hits); }) : inOrder(wanted, hits);
  var green = wanted.filter(function (target, index) { return ok[index]; }).map(function (target) { return target.id; });
  return {
    green: green,
    share: wanted.length ? green.length / wanted.length : 0,
    bars: wanted.map(function (target, index) { return { number: target.bar, ok: ok[index] }; })
  };
}
