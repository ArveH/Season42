# The Watching order is the user's, and held still

The Watching tab used to list one way — most recently watched first — recomputed from the data on
every draw. Marking an episode watched therefore moved that series to the top under the user's
finger, and the next tap landed on a different series than the one they had aimed at. The order is
now one of two the user picks between, Watched At or Title, and whichever they pick is taken as a
snapshot and held still until they ask for another one.

**Two orders, because "most recently watched" answers only half the question.** It is the right
order for working down what you are mid-way through, and the wrong one for finding a particular
series among twenty. Title order is the other half. They are offered as a segmented control above
the listing rather than hidden in a menu, so which one is on is readable without tapping anything,
and the choice is remembered between launches — it is a preference, not a mode entered and left.

**Held still, because a list that reorders under a tap is a list that cannot be tapped twice.**
The snapshot is re-taken when the user picks an order, and when they arrive on the tab from
another tab. Nothing else re-takes it: not marking watched, not taking a watch back, not editing a
series, and — this is the deliberate part — not returning from a sheet opened over the tab. A
sheet is not leaving the tab. Editing the third row down and coming back to find the list
rearranged is a smaller version of the same complaint, and the fix would not be a fix if it left
that case in.

**Taking a watch back now stamps Watched At, because the freeze is what made the old rule
unnecessary.** The stamp used to survive an un-watch, and the reason was written into the code: a
mistap should not move a series down the list. Under a held-still order nothing moves down the
list, so the rule was protecting against something that can no longer happen — and it was buying
that protection with an inaccuracy, leaving a series stamped with a watch the user had taken back.
Both directions stamp now, which changes what the stamp means: not "when did I last see an
episode" but "when did I last move through this series". The Watching Order is ordering progress,
and that is the honest field to order it by.

**A Status change leaves the row where it is, dimmed.** Answering Finished or Waiting from a row
does not remove it — it lapses it: the row dims, says its new Status where the Position was, and
offers Edit alone. This is the freeze applied to membership as well as order, and it is what makes
a mis-tapped Finished cheap: the user fixes it on the row they mis-tapped, in the form they
already have a button for, and the row un-lapses in place. Sweeping it out of the listing would
send them to the Library tab to hunt for a series they had just been looking at.

**Deletion is the one thing the freeze does not hold.** The snapshot is a list of ids re-resolved
against the Library on every draw, so a series deleted while the tab is frozen drops out at once
and everything else keeps its place. Position is what is frozen; existence never is. A row for a
series that no longer exists has nothing to undo and nothing to draw.

**The Waiting listing is untouched.** It stays ordered by soonest Next Episode Date, which answers
a different question — what is back next — and which Title order would destroy. The two buttons
govern the Watching listing and say nothing about the one below it.

## Considered Options

- **Keep one order and simply stop it recomputing.** Rejected: it fixes the tap problem and leaves
  the user with no way to find a series by name in a long list. The complaint that started this
  was about tapping; the second order is what makes the tab usable for the other thing people do
  with it.
- **Make the order a live sort — pick "Last watched" and have the list re-sort as stamps change.**
  Rejected: that is the current behaviour with a label on it. The series would still jump under
  the finger whenever that order was selected, which is the entire defect.
- **Re-take the snapshot on every appearance of the tab, sheets included.** Rejected as above: the
  edit button added to each row makes sheet-return a common path, not a rare one.
- **Restore Watched At to its previous value on an un-watch** rather than stamping the moment of
  the un-watch. Rejected: the app keeps no history to restore from, and would have to start
  keeping one to serve a case the user hits rarely. Stamping now is one line and is true to what
  the field has come to mean.
- **Change a Tracked Movie's `watchedAt` to match.** Rejected: nothing orders by it, and it
  answers a genuinely different question — when the film was watched, a fact about the film. The
  two fields stopped being one idea here, and the glossary says so rather than pretending
  otherwise.
- **Sweep a Finished or Waiting row out of the listing immediately.** Rejected on the user's own
  reasoning: the tap that lapses a row is exactly the tap most likely to be a mistake, and the
  cheapest place to undo it is the row it happened on.
- **Strip a leading "The" when ordering by Title.** Rejected: it is a per-language rabbit hole,
  and it surprises the user by filing a series somewhere other than where they typed it. Titles
  order by `localizedStandardCompare`, so case and diacritics behave as a reader expects and "The
  Bear" files under T.

## Consequences

The Watching listing can now disagree with the Library about what is in it, for as long as the
user stays on the tab. That is the point, and the dimming is what keeps the disagreement honest:
a Lapsed Row never claims to still be Watching, and never offers a next episode to mark.

The freeze cuts the other way too. A series set to Watching from a Waiting row leaves the
Waiting listing at once — that listing is live — and is not in the snapshot, so left alone it
would vanish from the tab, and an only series would leave the tab showing its empty state over a
Library that holds a Watching series. It is appended below the snapshot instead, drawn as any
Watching row, several joiners in the order in force. Nothing above it moves, which is all the
freeze asks. It is not adopted into the snapshot: that would be a write on read, and the row set
back to Waiting simply returns to the Waiting listing on the same screen, where the mis-tap is
undone. The next re-take sorts it in.

`lastWatchedAt` no longer means what its name says, and the glossary carries the discrepancy
rather than the code being renamed around it. Anything that comes to want "when did the user last
see an episode" — a history, a streak, a stat — will have to record that separately, because this
field has stopped answering it.

The chosen order lives outside the Library, in the app's preferences. It is not a Library Entry
and the store that holds the user's own things (ADR-0005) is not where a preference about a
listing belongs. The Appearance choice lands in the same place for the same reason.

## Addendum, 2026-09-08: a pull re-takes the snapshot too

"Nothing else re-takes it" left the user with no way to ask for a fresh listing on the tab
itself: a listing full of Lapsed Rows could only be swept by picking the other order or by a
detour through another tab. Pulling the listing down now re-takes the snapshot, the third moment
beside picking an order and arriving, and the only one the user asks for outright. It is the
gesture every iPhone list has taught them means "sort this out now", which is exactly what a
deliberate re-take is, and it changes nothing about the freeze: rows still hold still under a
tap, a sheet closing is still not an arrival, and the search text and the Waiting listing are
untouched by it. There is nothing to fetch, so the platform's spinner shows for as long as the
instant re-take takes and no longer.

## Addendum, 2026-10-24: the Watch App re-takes when it comes to the front

The Watch App (#140) has no tabs to arrive on, no order picker and no pull. Its re-takes are
the app launching and the app becoming active, which on a watch is the user raising their wrist
to look: the nearest thing it has to arriving on the tab. Each of those re-takes also reads the
Watching Order afresh from iCloud's key-value store (ADR-0022), since the order in force there
is whichever the user last picked on the phone. Reading it writes nothing back. Between re-takes
the listing is held still exactly as on the phone: a change synced in from the phone moves no
row, and a series deleted there drops out at once. So, since #142, does a series whose Status
the phone moves off Watching: the Watch App draws a Lapsed Row only for an answer given on the
watch, so the undo sits on the row that was mis-tapped, and leaves out one lapsed elsewhere
rather than holding a row it has no way to explain.

## Addendum, 2026-12-12: becoming Watching is activity, and Watched At is now Last Activity

A series added as Watching had no stamp, and a series without one sorts below every series that
has one. So the series the user had just started landed at the bottom of the listing, under ones
untouched for months. A series' Status becoming Watching now stamps it as well, whether it was
added that way or set there later from any other Status. It tops the listing at the next re-take
and stays there until another series has activity. The freeze is unchanged, and Title order makes
no exception for a new series.

The stamp had already widened from "last saw an episode" to "last moved through this series", and
this widens it again, to "last did something with it". The glossary's name follows: Watched At is
Last Activity, and the order's button reads Recent rather than "Last watched", which a series never
watched would make untrue. The stored field, the remembered order's raw value and the export's key
keep their names, so nothing the user has synced, chosen or exported changes shape.

- **A separate "started watching" date** was rejected: a schema change to a synced store, to order
  by the later of two dates where one will do.
- **Falling back to the date added** for a series with no stamp was rejected: it misses the series
  added as Planned long ago and started today. Series already Watching and never stamped are not
  back-filled either; they stay at the bottom until touched.
- **Pinning a new series on top until its first episode is watched** was rejected: one added and
  never started would sit above those the user is working through.
- **Exempting the undo of a mis-tapped Finished** was rejected: it needs the old stamp kept to
  restore. The row holds still where it was mis-tapped, and has usually just been watched anyway.
- **Counting a Position changed in the Edit form** was left out: the form is mostly for
  corrections, and the row's buttons are how watching is recorded.
