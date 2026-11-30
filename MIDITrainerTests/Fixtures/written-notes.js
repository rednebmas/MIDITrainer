// Checks that he plays the notes written on the page.
//
// With the click on, a written note counts when the same key is struck within `window` seconds of its beat.
// A grace note counts when its key is struck up to half a beat early. With the click off, timing is not
// judged: the written notes count when their keys come in order. Notes he adds are ignored. A tied note
// counts when the note it is tied from does.

var GRACE_LEAD_BEATS = 0.5;
var LOOK_AHEAD = 6;

function targets(take) {
  return take.notes.filter(function (note) { return note.played && !note.tied; });
}

function inTime(take, note, hit) {
  var seconds = (hit.beat - note.beat) * 60 / take.tempo;
  var early = note.grace ? GRACE_LEAD_BEATS * 60 / take.tempo : take.window;
  return hit.midi === note.midi && seconds >= -early && seconds <= take.window;
}

function matchInTime(take, wanted) {
  var used = {};
  var green = {};
  wanted.forEach(function (note) {
    var best = -1;
    take.played.forEach(function (hit, index) {
      if (used[index] || !inTime(take, note, hit)) return;
      if (best < 0 || Math.abs(hit.beat - note.beat) < Math.abs(take.played[best].beat - note.beat)) best = index;
    });
    if (best >= 0) { used[best] = true; green[note.id] = true; }
  });
  return green;
}

function matchInOrder(take, wanted) {
  var green = {};
  var at = 0;
  wanted.forEach(function (note) {
    for (var index = at; index < Math.min(take.played.length, at + LOOK_AHEAD); index++) {
      if (take.played[index].midi === note.midi) { green[note.id] = true; at = index + 1; return; }
    }
  });
  return green;
}

function carryTies(take, green) {
  take.notes.forEach(function (note, index) {
    if (!note.tied) return;
    for (var back = index - 1; back >= 0; back--) {
      var from = take.notes[back];
      if (from.midi === note.midi && from.staff === note.staff) { if (green[from.id]) green[note.id] = true; return; }
    }
  });
}

function barResults(wanted, green) {
  var bars = {};
  wanted.forEach(function (note) {
    if (!(note.bar in bars)) bars[note.bar] = true;
    if (!green[note.id]) bars[note.bar] = false;
  });
  return Object.keys(bars).map(Number).sort(function (a, b) { return a - b; })
    .map(function (number) { return { number: number, ok: bars[number] }; });
}

function verify(take) {
  var wanted = targets(take);
  var green = take.clickOn ? matchInTime(take, wanted) : matchInOrder(take, wanted);
  var hit = wanted.filter(function (note) { return green[note.id]; }).length;
  carryTies(take, green);
  return { green: Object.keys(green), share: wanted.length ? hit / wanted.length : 0, bars: barResults(wanted, green) };
}
