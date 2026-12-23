# Privacy Policy — Gymfy

**Last updated: 23 December 2026**

*Deutsche Fassung: privacy-policy.de.html*

Gymfy is a workout tracker for Android and iPhone. It has no account, no
server and no internet connection.

## The short version

**Nothing you enter into Gymfy leaves your phone unless you send it
somewhere.** The app contains no networking code of any kind — on Android it
does not even have the internet permission — so it cannot upload your data. The only ways data leaves
the app are listed under "When data leaves the app" below, and each one is
something you start or switch on.

## What Gymfy stores, and where

Everything you log or import — workouts, sets, weights, exercises, notes, body
measurements, progress photos, your name, bodyweight, height and birth year —
is written to a database inside the app's own private storage
on your device. Other apps cannot read it. Gymfy never transmits it. Other apps
see only what you choose to hand them: what you share through Health Connect,
the files and pictures described under "When data leaves the app", and the
live workout details the Gymfy watch app shows, all described below.

There is no user account, no sign-in, and no identifier of any kind is created
for you.

## What Gymfy does *not* do

- No analytics, telemetry or usage statistics
- No crash reporting
- No advertising and no ad identifiers
- No third-party SDKs that collect data
- No tracking across apps or websites
- No data sold or shared with anyone

## Permissions, and why each one exists

On iPhone, Gymfy asks only for notifications, and for your photos when you
add a picture. Run at startup, Health Connect and the watch app exist only on
Android.

**Notifications** — so the rest timer can alert you when a set's rest is over
while you are in another app or the screen is off, and for the workout
notification. While a workout is running, that notification shows the
workout's name, the exercise, which set you are on, the next set's weight and
reps and the rest countdown, with buttons to log that set, add 30 seconds or
skip the rest. It shows on the lock screen too — unless you have set Android
to hide sensitive notification content there, in which case the locked
screen shows only "Workout in progress" and the countdown, with no buttons.
On Android 16 and later, the phone may also show it as a live notification,
for example as a small countdown in the status bar. You can switch the workout
notification off under Settings → Rest timer. The app asks for the permission
when you start a workout, or the first time you start a timer. If you decline,
the app still works; you just get the on-screen countdown only.

**Live Activity (iPhone, iOS 17 and later)** — on iPhone, the running workout
appears as a Live Activity instead: on the lock screen and, on iPhones that
have one, in the Dynamic Island. It shows the same things and has the same
buttons, and it is visible while the iPhone is locked. Gymfy creates and
updates it on the iPhone itself; nothing is sent to Apple or anyone else for
it. You can switch it off under Settings → Rest timer, or for Gymfy in the
iPhone's own settings.

**Run at startup (`RECEIVE_BOOT_COMPLETED`)** — so a rest alert that is already
scheduled survives the phone restarting mid-workout. Gymfy does not run in the
background otherwise.

**Photos** — only when you add a progress photo or a picture to an exercise of
your own, and only for the picture you pick. The chosen image is copied into
the app's own private storage so it stays in Gymfy even if you later delete
the original from your gallery. Photos are never uploaded. Gymfy never opens
the camera.

**Health Connect — write exercise, read weight** — only if you switch Health
Connect on in Settings, and each one only for its own switch. See Health
Connect below.

## When data leaves the app — always because you asked

These features can move data off the device. Each one is started by you —
automatic backups by you switching them on, the watch by you installing the
Gymfy watch app — and the result goes only where you send it: a file you
save, a folder you pick, an app you choose or the watch you paired.

**Export** (Settings → Data → Export data) writes your logged data to a CSV or
JSON file at a location you pick. Where the file goes afterwards is up to you.

**Backup** (Settings → Data → Backup & restore) writes everything in Gymfy —
every logged entry, your settings, your progress photos and the pictures of
your own exercises — into one backup file. "Save a backup" writes it to a
location you pick. Automatic backup, off until you turn it on, writes one
weekly or after each workout into a folder you pick and keeps the ten most
recent there. Backup files are not encrypted: anyone, and any app, that can
open the folder they are in can read them, and where they go afterwards is up
to you — if you keep them in a folder another app syncs to the cloud, that
app uploads them. Restoring reads a backup file you choose; the Health
Connect switches are this phone's and are never taken from a backup.

**Share a plan** exports a training plan as a file or PDF through the system
share sheet. It contains the plan only — no logged sets, measurements or
photos.

**Share a review** (the share button on a monthly review or the Year in
Training) turns that review into a picture and hands it to the app you pick
in the system share sheet. The picture shows what the review shows: the
number of workouts, volume lifted, time trained, days trained and longest
streak, top exercises, records and most-trained muscles, set against the
period before. Nothing else is attached. Where sharing is not available,
Gymfy offers to save the picture to a location you pick instead.

**Wear OS watch** (Android only) — only if you install the Gymfy watch app on a watch paired
with your phone. While a workout is running, the phone sends the watch the
workout's name, the current exercise, which set you are on and how many you
have logged, the next set's weight and reps, and the rest countdown. The watch
sends back the buttons you press and the sets you log. Nothing else goes to
the watch: no history, measurements or photos. This goes through Google's
Wearable Data Layer, which is part of Google Play services on your phone and
watch, not through Gymfy itself, which still has no internet permission.
When the phone and watch are connected over Bluetooth the data goes directly
between them. When they are not, Google routes it through its own servers,
end-to-end encrypted. Google Play services is covered by Google's own privacy
policy. To stop it, uninstall the Gymfy watch app.

**Send feedback** (Help → Send feedback) opens *your* mail app with a draft
message. Gymfy does not send it; you read it, edit it and send it yourself. The
draft includes exactly two technical lines — the app version and your Android
version — and says so on screen. You can delete them before sending. No
personal data from the app is attached. If you send it, the developer receives
your message and your email address, uses them only to answer you and to fix
what you report, and keeps them no longer than that takes. The mailbox is a
Gmail account, so the mail is stored by Google.

## Import

Importing a history file (More → Import a history) reads a CSV you choose from
your own device. The file is parsed on the phone and nothing is uploaded.

## Health Connect (Android, optional)

Health Connect is Android's store for health and fitness data, kept on your
phone. Gymfy reads from it or writes to it only if you turn that on under
Settings → Health Connect. There are two switches, both off until you turn
them on, and each asks Health Connect for its own permission.

**Write workouts** (permission: write exercise). When you finish a workout,
Gymfy writes one exercise session to Health Connect: the type "strength
training", the start and end time, and the workout's name. Nothing else —
no sets, weights, reps, notes, measurements or photos. Workouts you finished
before turning this on are written only if you tap "Write past workouts". A
workout whose length was never recorded (some imported ones) is not written.
While writing is switched on, deleting a workout in Gymfy also deletes the
session Gymfy wrote for it.

**Read bodyweight** (permission: read weight). When you open Gymfy, or come
back to it, it reads the weight records of the last 30 days (further back if
you have not opened Gymfy for longer than that) and adds them to your body
measurements: one per day, the first weigh-in of that day, and only on days
where you have not entered a weight yourself. A weight you typed is never
replaced, a value you change or clear afterwards is left alone, and the same
record is never imported twice. Gymfy reads nothing else from Health Connect.

**It stays on your device.** Gymfy reads and writes Health Connect through
Android on the phone itself; it still has no internet access and sends
nothing anywhere. Other apps that *you* allow to read exercise data from
Health Connect can see the workouts Gymfy wrote there; what they do with
them is covered by their own privacy policies.

**Stopping and deleting.** Turn either switch off and Gymfy stops at once.
To revoke its permissions or delete what it wrote, tap "Manage in Health
Connect" in Gymfy's settings, or open Health Connect yourself (from Android
14, it is in Android's settings) and choose Gymfy. Workouts already written
stay in Health Connect when you switch writing off or uninstall Gymfy, until
you delete them there. Restoring a backup never switches either one on: both
switches keep the setting they have on this phone. Workouts Gymfy wrote there
that the restored backup does not contain are deleted from Health Connect the
next time Gymfy writes to it, as if you had deleted them in Gymfy. Weigh-ins
already imported are part
of your measurements in Gymfy and can be deleted there.

## Deleting your data

Uninstalling Gymfy deletes the database and every photo it holds. The only
copies left are the ones you made yourself — exports, backup files, and plans
or reviews you shared — and workouts you chose to write to Health Connect,
which stay there until you delete them (see Health Connect above). Gymfy has
no copy anywhere, so there is nothing to request and nobody to request it
from. Individual entries can be deleted inside the app at any time.

Because there is no server, **nothing is backed up for you**. On Android,
Gymfy also opts out of Android's own backup, so its data is not copied to your
Google account and is not carried over when you set up a new phone from your
old one. To keep a copy, or to move to a new phone, make a backup file (see
Backup above) and restore it there.

**On iPhone** it is different: like every app's data, Gymfy's is part of your
iPhone backup — in iCloud or on your computer — if you have that switched on.
Apple stores and encrypts that backup; Gymfy has no access to it. Restoring it
on a new iPhone brings Gymfy's data along, and deleting Gymfy does not remove
it from backups made before.

## Your rights

The only personal data that ever reaches the developer is a feedback mail you
chose to send. For that, you have the rights the GDPR gives you: to learn what
is held about you, to have it corrected or deleted, to restrict or object to
its use, and to receive it in a usable form. Write to the address below. You
can also lodge a complaint with a data protection supervisory authority.

## Children

Gymfy is not directed at children under 13 and collects no data from anyone.

## Changes to this policy

If a future version of Gymfy ever collects anything, this page will be updated
before that version ships, and the change will be described in the release
notes rather than made quietly.

## Who is responsible, and contact

Gymfy is developed and published by Joshua Mitry, who is the controller
responsible for it under the EU General Data Protection Regulation (GDPR).
Questions about this policy or about your data go to gymfy.dev@gmail.com.
