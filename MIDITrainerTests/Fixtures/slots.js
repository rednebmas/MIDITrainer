// He chooses the notes; the page gives the places. Each note written for the right hand is a place in time,
// filled when a right-hand key that belongs to the bar's chord lands within the window of it; the written
// pitch means nothing. What is written for the left hand is played as written, in any octave below the split.
//
// params.split    keys below this MIDI number are the left hand's, and so are written notes below it
// params.chords   the pitch classes the right hand may play in each bar, bar 1 first, going round again in a
//                 longer section; left out, any key fills a place
// params.least    how many of a bar's places must be filled; left out, all of them
// params.free     true when the right hand may also play between the places
//
// A bar is right when the left hand's notes are there, at least `least` places are filled, and, unless `free`,
// every right-hand key of the bar landed on a place (a chord struck on one place is fine). A bar spoiled by a
// key off its places shows none of them green, so the page shows it did not count; the left hand's notes
// still turn green. With the click off there is no time to judge, so the left hand's notes and the places are
// filled in the order he plays.

function wanted(take) {
  return take.notes.filter(function (note) { return note.played && !note.grace && !note.tied; });
}

function isLeft(take, midi) {
  return midi < ((take.params && take.params.split) || 0);
}

function allowed(take, bar, midi) {
  var chords = take.params && take.params.chords;
  if (!chords) return true;
  return chords[(bar - 1) % chords.length].indexOf(midi % 12) >= 0;
}

function fits(take, note, hit) {
  if (isLeft(take, note.midi)) return isLeft(take, hit.midi) && (hit.midi - note.midi) % 12 === 0;
  return !isLeft(take, hit.midi) && allowed(take, note.bar, hit.midi);
}

function barNumbers(notes) {
  var seen = {};
  notes.forEach(function (note) { seen[note.bar] = true; });
  return Object.keys(seen).map(Number).sort(function (a, b) { return a - b; });
}

function barStart(take, notes, bar) {
  var first = Math.min.apply(null, notes.filter(function (note) { return note.bar === bar; })
    .map(function (note) { return note.beat; }));
  return Math.floor(first / take.beatsPerBar) * take.beatsPerBar;
}

function reach(take) {
  return take.window * take.tempo / 60;
}

function inReach(take, notes, hit) {
  return notes.filter(function (note) { return fits(take, note, hit) && Math.abs(hit.beat - note.beat) <= reach(take); });
}

function nearest(notes, hit) {
  return notes.reduce(function (best, note) {
    return !best || Math.abs(hit.beat - note.beat) < Math.abs(hit.beat - best.beat) ? note : best;
  }, null);
}

function timedBar(take, notes, bar, hits) {
  var mine = notes.filter(function (note) { return note.bar === bar; });
  var start = barStart(take, notes, bar) - reach(take);
  var taken = {};
  var strays = 0;
  hits.filter(function (hit) { return hit.beat >= start && hit.beat < start + take.beatsPerBar; }).forEach(function (hit) {
    var near = inReach(take, mine, hit);
    var open = nearest(near.filter(function (note) { return !taken[note.id]; }), hit);
    if (open) taken[open.id] = true;
    else if (!near.length && !isLeft(take, hit.midi)) strays += 1;
  });
  return { taken: taken, strays: strays };
}

function inOrder(take, notes, hits) {
  var at = 0;
  var taken = {};
  notes.forEach(function (note) {
    for (var index = at; index < hits.length; index++) {
      if (fits(take, note, hits[index])) { taken[note.id] = true; at = index + 1; return; }
    }
  });
  return taken;
}

function spoiled(take, strays) {
  return strays > 0 && !(take.params && take.params.free);
}

function barResult(take, mine, taken, strays) {
  var left = mine.filter(function (note) { return isLeft(take, note.midi); });
  var places = mine.filter(function (note) { return !isLeft(take, note.midi); });
  var filled = places.filter(function (note) { return taken[note.id]; }).length;
  var least = (take.params && take.params.least) || places.length;
  return left.every(function (note) { return taken[note.id]; }) && filled >= Math.min(least, places.length) && !spoiled(take, strays);
}

function shown(take, mine, found) {
  return mine.filter(function (note) {
    return found.taken[note.id] && (isLeft(take, note.midi) || !spoiled(take, found.strays));
  });
}

function verify(take) {
  var notes = wanted(take);
  var untimed = take.clickOn ? null : inOrder(take, notes, take.played);
  var green = [];
  var bars = barNumbers(notes).map(function (bar) {
    var mine = notes.filter(function (note) { return note.bar === bar; });
    var found = untimed ? { taken: untimed, strays: 0 } : timedBar(take, notes, bar, take.played);
    shown(take, mine, found).forEach(function (note) { green.push(note.id); });
    return { number: bar, ok: barResult(take, mine, found.taken, found.strays) };
  });
  var right = bars.filter(function (bar) { return bar.ok; }).length;
  return { green: green, share: bars.length ? right / bars.length : 0, bars: bars };
}
