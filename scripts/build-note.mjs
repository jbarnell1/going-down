// The note that goes after "New in this build:" in play/BUILD.txt. A note that already begins with those words (or
// with them twice) is cut back to what follows, so the file never says "New in this build: New in this build: ...".
export function buildNote(raw) {
  let note = String(raw ?? '').trim();
  const lead = /^new in this build\s*:?\s*/i;
  while (lead.test(note)) note = note.replace(lead, '').trim();
  return note;
}

/** The BUILD.txt line for a note, or '' when there is none. */
export function buildNoteLine(raw) {
  const note = buildNote(raw);
  return note ? `New in this build: ${note}` : '';
}
