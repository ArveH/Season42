# Season42

An iPhone app for tracking which series and movies one person watches across streaming services. Everything the app knows is the user's own, entered by hand and kept in the user's own iCloud, with an Apple Watch companion, the Watch App.

## Language

**Library**:
The user's own collection of Tracked Series and Tracked Movies — everything the app stores, and the only place a series or a movie is held (ADR-0005). Kept in the user's own iCloud and shared between their iPhone and the Watch App, or on the iPhone alone where iCloud is unavailable to the app. Nothing the app does deletes it: a store the app can no longer open is moved aside and kept, never discarded (ADR-0023), and it syncs through iCloud (ADR-0022).
_Avoid_: user data, my shows, collection

**Library Entry**:
One thing in the Library, whichever kind it is — a Tracked Series or a Tracked Movie. What the Library tab lists, searches, filters and deletes; outside the Library nothing treats the two as one.
_Avoid_: item, record

**Library Filter**:
How the user has narrowed a listing of Library Entries: a search text matched against titles, a
Status, and a kind of Library Entry (series or movies). The parts combine, and an untouched filter
narrows nothing. The Library tab holds one, and so does the Watching tab, each its own: the
Watching tab's offers the search text alone for now, and narrows both of its listings as a view
over them, hiding rows that don't match and moving or re-taking nothing, since the Watching Order
is held still (ADR-0014). Because only a Tracked Series has a Status, filtering by one leaves no
movies in the listing.
_Avoid_: query, search criteria

**Tracked Series**:
A series the user has entered into the Library, including seasons, episode counts, and their watch position. "Tracked" is what marks it out from the series the user has merely heard of: it is one they chose to keep.
_Avoid_: show, subscription, my series

**Tracked Movie**:
A movie the user has entered into the Library. Carries only a watched/unwatched state (a watchlist entry is simply an unwatched Tracked Movie), held as `isWatched`. Marking one watched stamps the date; un-marking corrects the state and leaves the stamp alone — unlike taking back an episode of a Tracked Series, which stamps its Last Activity (ADR-0014).

**Description**:
What a Tracked Series or Tracked Movie is about, typed by the user or copied in from a search
and theirs to edit from there. Carried in code as `summary`, because SwiftData reserves the name
`description`.
_Avoid_: synopsis, blurb, note (as a name for this text — a Copy Note is a different thing)

**Status**:
Where a Tracked Series stands, as one of exactly five values the user sets by hand — Planned, Watching, Waiting, Finished, Dropped. Never derived from Position or dates.
_Avoid_: state, watch state

**Position**:
The season and episode of a Tracked Series the user has most recently watched.
_Avoid_: progress, bookmark

**Last Activity**:
The moment the user last did something with a Tracked Series they are watching: advanced the
Position, took a watch back, or made its Status Watching — by adding it as Watching or by setting
it there from any other Status, undoing a mis-tapped Finished included. The question it answers is
"when did I last touch this", not "when did I last see an episode" (ADR-0014), so a series never
watched can have one. Other edits are not activity, a Position corrected in the form among them;
nor is setting a Status other than Watching. One of the two Watching Orders the user can choose
between, where it is called Recent. Carried in code as `lastWatchedAt` and in the Library export
as `watchedAt`, both narrower than what they hold.

A Tracked Movie's `watchedAt` is a different idea wearing a similar name: when the movie was
watched, a fact about the film rather than a record of activity, and left alone by an un-mark.
_Avoid_: Watched At (its former name), last watched, last seen, watch history, last updated

**Watching Order**:
How the Watching tab lists the series the user is watching: by Last Activity or by Title, whichever
of the two they picked, remembered between launches, shared with the Watch App, and shown as the two of them side by side so
the one in force is readable without tapping. Taken as a snapshot and held still — marking an
episode watched, taking one back, or editing a series moves nothing on screen. It is re-taken
only when the user picks an order, arrives on the tab from another tab, or pulls the listing
down, the way many iPhone lists refresh; a sheet opened over the tab and closed again is not an
arrival (ADR-0014). The pull is the one re-take the user can ask for without leaving the tab or
changing the order, and it is a re-take and nothing more: there is nothing to fetch, the search
text stays, and a listing with no rows to pull offers no pull. A series whose Status becomes
Watching while the tab is held still — edited to it from a Waiting row — is appended below the
snapshot as an ordinary Watching row, several of them in the order in force, and is not part of
the snapshot: set back to Waiting it returns to the Waiting listing at once rather than lapsing, and
the next re-take sorts it in. Says nothing about the Waiting listing
below it, which is by when the series is next back and is not the user's to reorder.
_Avoid_: sort, sort order, last updated

**Lapsed Row**:
A Tracked Series still drawn in the Watching listing though its Status has stopped being
Watching — the visible cost of holding the order still, and taken deliberately: whoever answers
Finished by mistake undoes it on the row they mis-tapped rather than hunting for the series in
the Library. It draws dimmed, says its new Status where the Position was, and offers Edit and
nothing else, there being no next episode to mark on a series the user has said they are done
with. On the Watch App, which has no Edit, it offers Back to Watching in its place — the one
undo a mis-tapped Finished or Waiting needs, and the only Status change the Watch App makes
besides answering them. One that lapsed to Waiting is drawn there and not again in the Waiting listing below, until
a re-take sweeps it there. Setting the Status back to Watching un-lapses the row where it stands. A series deleted
from the Library is never one of these and never lingers: position is what is frozen, existence
never is (ADR-0014).
_Avoid_: stale row, ghost, orphan

**Watch App**:
The companion app on the user's Apple Watch: the Watching tab and nothing else — its Watching
listing and the Waiting listing below it, in whichever Watching Order the user picked on the
phone. What it does to a Tracked Series is what a Watching row on the phone does: mark the next
episode watched and take the last one back, by the same rules and stamping Last Activity the same
way — and, once the Position is at the last known episode, answer Finished or Waiting, with
Back to Watching, itself activity, on the Lapsed Row that leaves. Nothing else about a series is edited there, and
nothing is searched, added or deleted from it; no Tracked Movie is drawn on it. A series lapsed
by a change made on the iPhone is not a Lapsed Row on the Watch App: it is left out at once,
from the Waiting listing too until the next re-take sweeps it there.
_Avoid_: watch (lowercase, for the app — it collides with Watching and watched),
wrist app, watch extension

**Appearance**:
Whether the app draws light, dark, or however the device is drawing — the user's own choice, made
on the Settings tab and remembered between launches, and following the device until they make
one. Not the Library's to hold: it is a preference about the app, not something the user tracks
(ADR-0005). The only preference the Settings tab holds, which is no longer all the tab is for: it
also says which build the app is, links to the published privacy and support pages, and carries
the Attribution Notice.
_Avoid_: theme, dark mode, colour scheme

**Library Export**:
The whole Library written out to a file the user keeps, from the Settings tab — their own copy,
taken by hand and independent of iCloud and of the app being able to open its store. Never read
back automatically; it exists so a schema change or a sync gone wrong cannot be the end of the
user's data (ADR-0023).
_Avoid_: backup (for the file), sync, archive

**Attribution Notice**:
The credit TMDB's terms ask for — their mark, the wording naming what the app takes from TMDB and
from JustWatch, and TMDB's own sentence verbatim. Owed by the application and not by any screen
that draws a poster, so it has one permanent home at the foot of the Settings tab, and the Library
tab, the Watching tab and the Streaming Services list carry none (ADR-0019). The three search
sheets carry one as well, which is redundancy rather than a second obligation. Never a link: the
terms ask for the mark's presence, not for somewhere to tap.
_Avoid_: credit, disclaimer, TMDB logo (as a name for the whole notice)

**Next Episode Date**:
A user-entered, optional date on a Tracked Series recording when the next episode becomes
available. Drawn on every row that lists the series — both Library rows and both of the Watching
tab's — because when the next one lands is as much a reason to look at a series the user is
part-way through as one they are waiting on. Never a past-or-future judgement: a date that has
gone by is still what the row says. Where the series also carries a Release Slot the rows say the
Slot instead, and the date is kept and stays editable: the form holds both, and only the row
chooses (ADR-0016).

**Release Slot**:
When a series' episodes turn up week after week, as a weekday and a time of day the user enters
together — "Tuesdays at 21:00" — optional on a Tracked Series and set or unset as one thing;
there is no day without a time and no time without a day. It is wall-clock local and carries no
time zone: it is the user's own note about when to look, so it reads the same after they land
somewhere else. Nothing copies it, TMDB says nothing about it, and a Tracked Movie has none.

Drawn on every row a Next Episode Date is drawn on, and in preference to one where a series has
both, because a recurrence answers "when is it back" for longer than a single date does. The row
says the recurrence and nothing more — never the next occurrence worked out from today — so what
it says is what the user typed, as unjudged as a date that has gone by (ADR-0016).
_Avoid_: schedule, air time, release day, recurrence

**Next Episode Line**:
The one line a row that lists a Tracked Series says when the next episode lands on: the Release
Slot where the series has one, the Next Episode Date where it has only that, and nothing at all —
not an empty line — where it has neither. Which of the two is a property of the Tracked Series
rather than a choice each row makes, so that the Library's series row and the Watching tab's
Watching, Waiting and Lapsed rows cannot disagree about it (ADR-0016).

It says what the user entered and never changes on its own: no date is worked out from a Release
Slot to draw, and no date already entered is judged against today. The Waiting listing's order is
the one place the coming occurrence of a Slot is worked out at all, and it is ranked by, never
drawn.
_Avoid_: schedule, subtitle, next-up line

**Streaming Service**:
One of the services the user has registered, kept as a list they add to, rename, merge and
delete themselves, and optionally carrying a Logo. A Tracked Series or Tracked Movie names at
most one of them as where the user watches it, and names the service itself rather than a copy
of its name, so renaming one renames it everywhere it is named. An entry may name none. Says
nothing about global availability: it is where this user watches, not where the thing can be
watched.

How many entries name one is the Library's to answer, not the service's: the Streaming Services
tab draws that count beside each service and the delete confirmation counts it before un-setting
them, and a count read back off the service itself is one no view is told has changed (ADR-0018).

No two services the user registers share a name, case aside, but an iCloud sync can bring in
a duplicate from another device. Nothing merges duplicates on its own: the user merges one
service into another, which moves every entry on it to the other, gives the other its Logo if
the other has none, and deletes it (ADR-0025).
_Avoid_: channel, platform, provider, label

**Logo**:
The image the user has adopted onto a Streaming Service, held on it as bytes. Once adopted it
is theirs: renaming the service does not disturb it, and nothing ever refreshes it — which is
why nothing is remembered about where it came from (ADR-0007). A service may carry none. A
Library Entry's row draws the Logo where its service has one and the service's name where it
has not; where a Logo slot is drawn regardless — as beside the name in the Streaming Services
tab — the `tv` symbol in secondary grey stands in for a Logo that isn't there.
_Avoid_: icon, artwork, provider logo, image

**Poster**:
The picture of a Library Entry the user adopted with a Copy, held on
the entry as bytes exactly as a Logo is held on a Streaming Service, and for the same reason: what
the app has adopted must draw with the BFF stopped, unreachable or never deployed, which the
Library and Watching tabs need of it (ADR-0013). Once adopted it is theirs: nothing
refreshes it, and no TMDB identifier is kept beside it, so re-adopting means searching again.
Theirs to be rid of, too — the form shows the adopted Poster with a Remove that takes the Poster
and nothing else with it, as the adopted Logo has. An entry may carry none, and a Poster that
would not fetch costs a picture and nothing else: everything else still copies. Where a Poster
slot is drawn and there is none to draw, the `photo` symbol in secondary grey stands in — a
different symbol from the `tv` that stands in for a missing Logo, so that where the two are drawn
together "no poster" and "no logo" never look alike. Every row that lists a Library Entry leads
with the slot — both Library rows, and the Watching tab's Watching and Waiting rows — so a column
of rows lines up whether or not there is a Poster to draw.
_Avoid_: cover, artwork, image, thumbnail

**Watch Provider**:
A service TMDB knows of, with a name and a logo. Kept in the BFF, in a daily snapshot of one
region's providers, and never stored by the app: it reaches the app only as a search result to be
offered, and is gone the moment the sheet closes. It is what a search offers, not a thing the user
owns. A Streaming Service is what the user registers; a Watch Provider is where the picture on
it may have come from, and the two part company the moment the user renames one (ADR-0007).
_Avoid_: streaming service, provider logo, TMDB service

**Logo Store**:
Where the BFF keeps the logo images it has fetched, one file per Watch Provider logo under the
path TMDB published it at. It fills itself: the first ask for a logo fetches it from TMDB, and
every ask after that is served from the store until the logo has aged past the lifetime the
deployment set — a day by default, and never more than the six months TMDB's terms allow — at
which point it is dropped and the next ask fetches it again (ADR-0020). Nothing in it needs
invalidating, a logo TMDB has published not changing under its own path, so what the limit answers
is what a kept image is worth and a clause in someone else's terms, never staleness. The current snapshot is what it will serve — a path
no Watch Provider names is refused before the store is touched at all, which is the whole of the
route's path validation (ADR-0008). Like the snapshot beside it, it holds nothing the user owns:
deleting it costs fetches.
_Avoid_: logo cache, image proxy

**Poster Store**:
Where the BFF keeps the poster images it has fetched, one file per series or movie under that
entry's id — deliberately not under the path TMDB published it at, as the Logo Store is
(ADR-0012). The id is only half the key: TMDB numbers its series and its movies apart, so the two
are kept apart in the store as well and a shared number is no collision. It fills
itself the way the Logo Store does, and drops a poster that has aged past the same lifetime for
the same reason (ADR-0020); what differs is the key, and what it costs. A hit is
answered without asking TMDB anything at all, and only a miss pays a
details call to find the poster and then the image itself. Nothing is remembered about a series or
a movie TMDB has no poster for. Like the stores beside it, it holds nothing the user owns: deleting it
costs fetches, which is the whole of what an eviction costs too.
_Avoid_: poster cache, image proxy

**Rate Limit**:
How much of the BFF one caller may have: a number of requests within a window, counted per caller
and refused with `429` past it (ADR-0017). What it protects is the TMDB access token's allowance
and the bill for the machine, never the token itself, which reaches no caller at all — so it is a
limit rather than a key, and a repository anyone can read is what made it necessary. `/health` is
outside it, the probe not being a caller. A **caller** is one address as fly-proxy reports it, or
the connection's own where there is no proxy; the count is one machine's, so it is a share of one
machine rather than of the service.
_Avoid_: throttle, quota, API limit

**Series Match**:
A series a search matched: an id and a name, and nothing else. What a search lists, so the user
can tell which of several similar titles is theirs. Someone else's data, never stored — the id is
TMDB's and only ever the thing the next question is asked with, and the Library holds what the
user copied rather than a link back to someone else's record (ADR-0002). A Series Match is to a
Tracked Series what a Watch Provider is to a Streaming Service: what a search offers, not a thing
the user owns.
_Avoid_: search result, TMDB series, candidate

**Series Details**:
What the user reads about the one series they opened from a search: its name, its original name,
what it is about, whether there is a poster to be had, and every season TMDB lists with its
episode count — season 0, the specials, among them, because the BFF translates TMDB's shape and
leaves the app's product decisions to the app. Whether there is a poster is a yes or a no and never
TMDB's path to it: the poster is asked for by the same id, which is what makes that ask safe with
no allowlist to check it against (ADR-0012). This is what a Series Match's id is asked the next
question with, and the only question there is to ask with it. Someone else's data like the Series
Match it was opened from, never stored: it is read, and what reaches the Library is what the user
copied out of it by hand (ADR-0002).
_Avoid_: series info, TMDB record, metadata

**Movie Match**:
A movie a search matched: an id and a title, and nothing else. What a search lists, so the user
can tell which of several similar titles is theirs. Someone else's data, never stored — the id is
TMDB's and only ever the thing the next question is asked with (ADR-0002). A Movie Match is to a
Tracked Movie exactly what a Series Match is to a Tracked Series; they are separate terms because
they are separate asks of the BFF, and a movie is titled where a series is named.
_Avoid_: search result, TMDB movie, candidate

**Movie Details**:
What the user reads about the one movie they opened from a search: its title, its original title,
what it is about, and whether there is a poster to be had — a yes or a no and never TMDB's path
to it, exactly as a Series Details answers it. No seasons, which is the whole of what
separates it from a Series Details: a movie is one thing to watch, so nothing about it is
flattened and nothing about a Copy of it is invented. This is what a Movie Match's id is asked the
next question with, and the only question there is to ask with it. Someone else's data like the
Movie Match it was opened from, never stored (ADR-0002).
_Avoid_: movie info, TMDB record, metadata

**Copy**:
Taking a Series Details into the form the search was opened over: its name becomes the Title, its
overview becomes the Description, its seasons become the app's, flattened to what the app can hold
(ADR-0011), and the poster the detail screen drew becomes the Poster — the very bytes the user
looked at, fetched once rather than twice (ADR-0013). Nothing else moves — Status, Position,
Streaming Service, Next Episode Date and
the watched state are the user's alone, and TMDB's answer says nothing about them. From the moment
it lands, everything copied is the user's own, as editable as if they had typed it and saved no
sooner: the Library holds what was copied, never a link back to where it came from (ADR-0002).
Because the flatten invents episode counts, every invention is stated on the detail screen before
Copy is tapped, as a Copy Note.

Copying a Movie Details is the same act with less in it: the title becomes the Title, the overview
becomes the Description, and the poster the detail screen drew becomes the Poster, on the same
terms as a series' — the very bytes the user looked at. That is all there is. No seasons to flatten
means nothing invented and so no Copy Note, and the Streaming Service and the watched state are
the user's alone as they are for a series.
_Avoid_: import, sync, add from TMDB

**Copy Note**:
One thing a Copy would do that the user could not have read off TMDB's answer: a season dropped, a
season invented and whose count it borrowed, that no aired season was listed at all, or a Position
the copied seasons would move. Every one of them is on the detail screen before Copy is tapped, and
a moved Position is said again on the form afterwards — the screen that warned of it is gone by
then. Each carries its own wording, because the words are the promise ADR-0011 makes rather than a
matter of layout.
_Avoid_: warning, caveat, disclaimer
