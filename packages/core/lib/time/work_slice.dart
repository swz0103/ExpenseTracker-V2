/// How long work kept on the screen's isolate runs before it lets the
/// screen draw: half a frame at 60 Hz. The book's writes made apart, the
/// journal's posting in the background and an import's reading all
/// pause at it, so a change for faster screens is made here once
/// (review 115 R115-6).
// Exception to the motion scale: a share of a frame's time, not a
// movement.
const workSlice = Duration(milliseconds: 8);
