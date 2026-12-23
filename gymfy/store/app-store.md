# Gymfy im App Store

Alles hier läuft auf dem Mac. Windows kann keine iOS-Apps bauen.

Wenn alles eingerichtet ist, sind es zwei Befehle, beide in `gymfy/ios`:

```
fastlane beta      # baut Gymfy und lädt es nach TestFlight
fastlane release   # schickt den neuesten TestFlight-Build zur App-Prüfung
```

Die Lanes stehen in `ios/fastlane/Fastfile`. Die Versionsnummer (`1.0.0`) kommt
aus `pubspec.yaml`, genau wie bei Android. Die Build-Nummer wählt `beta` selbst:
immer eins mehr als der letzte Upload, denn App Store Connect nimmt keine
Nummer zweimal an.

Gymfy erscheint nur fürs iPhone (iPads können es im Kompatibilitätsmodus laden)
und ist **kostenlos, ohne In-App-Käufe** — das verlangt die Lizenz der
Muskel-Map-Grafiken, siehe `assets/musclemap/README.md`. Die 99 $ im Jahr für
das Apple Developer Program zahlst du, nicht deine Nutzer; das ändert daran
nichts.

---

## Einmalig: einrichten

### 1. Apple Developer Program

Unter developer.apple.com/programs mit deiner Apple-ID beitreten (99 $ pro
Jahr). Ohne die Mitgliedschaft gibt es weder TestFlight noch den App Store. Die
Freischaltung kann ein, zwei Tage dauern.

### 2. Den Mac vorbereiten

1. **Xcode** aus dem Mac App Store installieren, einmal öffnen und die
   zusätzlichen Komponenten installieren lassen.
2. **Deine Apple-ID in Xcode:** Xcode → Settings → Accounts → `+` → Apple ID.
   Darüber legt Xcode später die Zertifikate zum Signieren selbst an.
3. **Homebrew** (brew.sh), dann im Terminal:
   ```
   brew install fastlane cocoapods
   ```
4. **Flutter** in derselben Version wie auf Windows installieren
   (docs.flutter.dev → macOS). `flutter --version` sollte `3.44.7` zeigen.
   `flutter doctor` sagt dir, was noch fehlt.
5. Das Repository holen:
   ```
   git clone https://github.com/Joshynaldo/Gymfy.git
   ```

### 3. Erster Start auf deinem iPhone

1. iPhone per Kabel anschließen. Auf dem iPhone: Einstellungen → Datenschutz &
   Sicherheit → Entwicklermodus einschalten (es startet dafür neu).
2. `Gymfy/gymfy/ios/Runner.xcworkspace` in Xcode öffnen (die `.xcworkspace`,
   nicht die `.xcodeproj`). Links **Runner** anklicken → Target **Runner** →
   **Signing & Capabilities** → bei **Team** dein Team wählen. „Automatically
   manage signing“ bleibt an.

   Dann dasselbe für das zweite Target **GymfyLiveActivity**: dort dasselbe
   Team wählen. Das ist die Live-Aktivität, ein kleines eigenes Programm in der
   App mit der Bundle-ID `de.kopten.gymfy.LiveActivity`. Xcode legt die ID
   beim ersten Signieren selbst an, du musst im Apple-Portal nichts eintragen.
   Fehlt das Team hier, bricht der Build mit „Signing for "GymfyLiveActivity"
   requires a development team“ ab.
3. Im Terminal in `Gymfy/gymfy`:
   ```
   flutter pub get
   flutter run
   ```
   und das iPhone als Gerät wählen. Beim ersten Mal musst du dem Entwickler auf
   dem iPhone vertrauen (Einstellungen → Allgemein → VPN & Geräteverwaltung).
4. **Committen, was dabei entstanden ist** — alles, was `git status` jetzt
   zeigt. Die Team-Wahl steht in `ios/Runner.xcodeproj/project.pbxproj`, und
   der erste Build legt meist `ios/Podfile` und `ios/Podfile.lock` an und
   ergänzt `ios/Flutter/*.xcconfig`. Das gehört alles ins Repository (die
   Team-ID ist nicht geheim, sie steht in jeder signierten App).
   `fastlane beta` verweigert sonst den Start, weil es nur sauber committeten
   Code hochlädt.

**Auf dem iPhone durchtesten**, bevor irgendetwas zu Apple geht. Gymfy lief
bisher nur auf Android, und Windows konnte den iOS-Build nicht ausprobieren:

- Onboarding, ein Training loggen, Pausentimer: Kommt nach der Pause die
  Benachrichtigung, auch wenn Gymfy im Hintergrund ist?
- Fortschrittsfoto und Bild für eine eigene Übung aus der Mediathek wählen
- Einstellungen → Daten: Export, Backup speichern, Backup wiederherstellen
- **Automatisches Backup:** Ordner wählen, Gymfy ganz schließen, wieder
  öffnen, ein Training abschließen. Landet ein Backup im Ordner? Ob iOS den
  Ordnerzugriff über einen Neustart der App hält, ist ungetestet.
- Monatsrückblick teilen (auf dem iPhone bietet Gymfy das Speichern an)
- Hilfe → Feedback senden öffnet die Mail-App
- **Live-Aktivität:** eigene Testliste im nächsten Abschnitt
- Health Connect und die Uhr gibt es auf dem iPhone nicht. Sie dürfen nirgends
  auftauchen.

#### Die Live-Aktivität testen

Der ganze iPhone-Teil ist auf Windows geschrieben und **noch nie kompiliert
worden**. Rechne beim ersten Build mit Fehlermeldungen: Schick mir den Text
aus Xcode, dann behebe ich sie.

Du brauchst ein iPhone mit **iOS 17 oder neuer**. Die Dynamic Island haben das
iPhone 14 Pro und Pro Max und die meisten Modelle seit dem iPhone 15; auf allen
anderen siehst du nur den Sperrbildschirm. Teste **ohne angeschlossenes
Xcode** (App auf dem iPhone antippen statt „Run“), denn mit Debugger hält iOS
Gymfy im Hintergrund wach, und genau das soll der Test ja ausschließen.

| # | Das tust du | Das soll passieren |
|---|---|---|
| 1 | Training starten, eine Übung hinzufügen, iPhone sperren | Auf dem Sperrbildschirm: Trainingsname, Übung, „Satz 1 von …“. Kein Dialog hat nach einer Erlaubnis gefragt. |
| 2 | Einen Satz loggen, zum Home-Bildschirm wischen | Dynamic Island: links die Hantel, rechts der Countdown in deiner Akzentfarbe |
| 3 | Die Insel gedrückt halten | Erweitert: Übung, Satz, „Als Nächstes: …“, Countdown und drei Buttons, nichts abgeschnitten |
| 4 | iPhone gesperrt: **+30 s**, dann **Pause überspringen** | Der Countdown springt weiter, dann verschwindet er |
| 5 | iPhone gesperrt: **Satz loggen** | Die Anzeige springt auf den nächsten Satz, eine Pause startet. In Gymfy steht der Satz **genau einmal**. |
| 6 | Dasselbe, aber so gesperrt, dass Face ID dich nicht sieht | Geht es ohne Entsperren, oder verlangt iOS erst Face ID? Apples Anleitung ist da nicht eindeutig. Beides ist in Ordnung, schreib mir nur, was passiert. |
| 7 | Pause ablaufen lassen, iPhone gesperrt | „Pause vorbei“ statt 0:00, dazu der Hinweis mit Ton |
| 8 | Eine zweite App mit Live-Aktivität starten (Uhr → Timer) | Gymfy schrumpft auf den kleinen Kreis mit dem Countdown |
| 9 | Gymfy im App-Umschalter wegwischen, dann **Satz loggen** drücken | „Tippen, um Gymfy zu öffnen“ ohne Buttons. Geloggt wurde nichts. |
| 10 | Darauf tippen | Gymfy öffnet sich, die Buttons sind wieder da |
| 11 | Training beenden, und ein zweites Mal: verwerfen | Die Live-Aktivität verschwindet sofort |
| 12 | Akzentfarbe und Sprache wechseln, während sie läuft | Beides ändert sich in der Live-Aktivität mit |
| 13 | Gymfy → Einstellungen → Pausentimer → **Live-Aktivität** aus | Sie verschwindet und kommt nicht wieder, bis du sie einschaltest |
| 14 | iPhone-Einstellungen → Apps → Gymfy → Live-Aktivitäten aus, zurück zu Gymfy | Bei „Live-Anzeige“ steht, dass sie ausgeschaltet ist |

Zwei Grenzen setzt iOS selbst: Nach acht Stunden beendet es jede
Live-Aktivität, und **starten** darf Gymfy sie nur, während es offen ist.
Aktualisieren geht auch im Hintergrund.

### 4. App Store Connect: App anlegen und API-Schlüssel

**Die App anlegen:** appstoreconnect.apple.com → Apps → `+` → Neue App:

| Feld | Wert |
|---|---|
| Plattform | iOS |
| Name | Gymfy — ist der Name schon vergeben, hängt eine kurze Ergänzung an, z. B. „Gymfy – Workout Log“ |
| Primäre Sprache | Deutsch oder Englisch |
| Bundle-ID | `de.kopten.gymfy` (steht in der Liste, sobald Schritt 3 gelaufen ist) |
| SKU | `gymfy` (nur für dich, Nutzer sehen sie nie) |

**Den API-Schlüssel für fastlane anlegen:** Benutzer und Zugriff →
Integrationen → App Store Connect API → Teamschlüssel → `+`. Name `fastlane`,
Zugriff **App-Manager**.

- Die `.p8`-Datei lässt sich **nur einmal** herunterladen. Leg sie nach
  `~/.appstoreconnect/` und sichere sie zusätzlich woanders. Sie gehört nie ins
  Repository (`*.p8` ist dort ignoriert).
- Dann in `gymfy/ios`:
  ```
  cp fastlane/.env.example fastlane/.env
  open -e fastlane/.env
  ```
  und Schlüssel-ID, Aussteller-ID (die UUID über der Liste) und den Pfad zur
  `.p8`-Datei eintragen. `fastlane/.env` ist ebenfalls ignoriert.

### 5. App Store Connect: die Angaben, die Apple einmal will

**App-Informationen**

| Feld | Wert |
|---|---|
| Kategorie | Gesundheit und Fitness |
| Datenschutzrichtlinie (URL) | https://joshynaldo.github.io/Gymfy/privacy-policy.html |
| Inhaltsrechte | siehe unten — **deine Entscheidung** |
| Altersfreigabe | den Fragebogen überall mit „Nein“ bzw. „Keine“ beantworten → 4+ |

**Inhaltsrechte:** Apple fragt, ob die App Inhalte Dritter enthält. Bei Gymfy
**ja**: die Übungsanimationen (ExerciseGymGifsDB, mit schriftlicher Erlaubnis
des Autors) und die Muskel-Map (gekauftes Envato-Item). Danach fragt Apple, ob
du alle nötigen Rechte daran hast. Das beantworte bitte selbst und mit Blick
auf `TODO.md`: Der Autor der Animationen schreibt selbst, dass er die
Urheberrechte an den Bildern nicht besitzt.

**App-Datenschutz:** „Nein, wir erheben keine Daten aus dieser App.“ Das
stimmt, weil Gymfy keinerlei Netzwerkcode hat. Das iCloud-Backup des iPhones
macht Apple, nicht die App, und eine Feedback-Mail schickt der Nutzer selbst
aus seiner Mail-App.

**Preise und Verfügbarkeit:** Preis **0 (kostenlos)**. Keine In-App-Käufe
anlegen.

**Exportbestimmungen:** Musst du nicht beantworten. `ios/Runner/Info.plist`
erklärt mit `ITSAppUsesNonExemptEncryption = NO`, dass Gymfy keine eigene
Verschlüsselung nutzt.

**Die Seite der Version** (Version 1.0.0 → iOS-App):

- **Screenshots:** mindestens drei vom iPhone mit 6,9-Zoll-Display (1320 × 2868
  oder 1290 × 2796 Pixel). Die kleineren Größen rechnet Apple daraus ab.
- **Beschreibung, Schlüsselwörter, Support-URL**
  (`https://joshynaldo.github.io/Gymfy/`).
  - Die Texte aus `play-listing.md` sind ein guter Start, aber **nicht 1:1**:
    Health Connect und die Wear-OS-Uhr gibt es auf dem iPhone nicht und dürfen
    in der Beschreibung nicht vorkommen. Aus der Trainingsbenachrichtigung wird
    hier die Live-Aktivität auf dem Sperrbildschirm und in der Dynamic Island.
  - Ein Wort wie „Android“ lehnt Apple im Store-Text ab.
- **Hinweise für die Prüfung:** „No account or login. All data stays on the
  device.“

---

## Ein Release

1. **Version festlegen:** Für eine neue Version in `pubspec.yaml` die Zahl
   vor dem `+` erhöhen, z. B. `1.0.0+1` → `1.0.1+2`, committen und pushen. Für
   einen weiteren Testbuild derselben Version musst du nichts ändern.
2. **Nach TestFlight:**
   ```
   cd gymfy/ios
   fastlane beta
   ```
   Apple verarbeitet den Build 10 bis 30 Minuten und schickt dir dann eine
   Mail. Beim allerersten Build: In App Store Connect → TestFlight dich selbst
   als internen Tester eintragen. Dann die App **TestFlight** auf dem iPhone
   installieren und Gymfy darüber.
3. **Auf dem iPhone testen.**
4. **Zur Prüfung:**
   ```
   fastlane release
   ```
   Das schickt genau den Build, den du getestet hast. Fehlt in App Store
   Connect noch eine Pflichtangabe aus Schritt 5, bricht es mit einer Liste
   ab, was fehlt. Die allererste Einreichung geht oft leichter direkt in App
   Store Connect: Build auswählen → „Zur Prüfung hinzufügen“.
5. Nach der Freigabe (meist ein bis zwei Tage) kommt eine Mail. Erst wenn du in
   App Store Connect auf **„Diese Version veröffentlichen“** drückst, geht sie
   live. Soll das automatisch passieren, setz `automatic_release` im Fastfile
   auf `true`.

---

## Wenn etwas schiefgeht

- **`ensure_git_status_clean` schlägt fehl:** Es gibt ungespeicherte
  Änderungen, oft `Podfile.lock`. Committen und pushen, dann noch einmal.
- **Fehler beim Signieren:**
  - Ist in Xcode unter Signing & Capabilities ein Team gewählt, und zwar für
    **beide** Targets, Runner und GymfyLiveActivity?
  - Ist deine Apple-ID unter Xcode → Settings → Accounts eingetragen?
  - Den genauen Fehler zeigt Xcode selbst: Product → Archive.
- **„Cycle inside Runner“ beim Bauen:** In Xcode → Target Runner → Build Phases
  muss **Embed Foundation Extensions** über **Run Script** und **Thin Binary**
  stehen. So liegt es im Repository; Xcode verschiebt die Phase manchmal, wenn
  man am Target etwas ändert.
- **Live-Aktivität erscheint nicht:** iPhone-Einstellungen → Apps → Gymfy →
  Live-Aktivitäten eingeschaltet? iOS 17 oder neuer? Unter iOS 16 zeigt Gymfy
  absichtlich keine.
- **Mail von Apple mit `ITMS-90683` („Missing purpose string“):** Apples
  Prüfung findet Kamera-Code im Foto-Auswahl-Paket, obwohl Gymfy die Kamera
  nie öffnet. Dann in `ios/Runner/Info.plist` den genannten Schlüssel ergänzen,
  z. B. für `NSCameraUsageDescription`: „Gymfy does not use the camera.
  Pictures are picked from your photo library.“ Danach `fastlane beta` noch
  einmal.
- **Mail mit `ITMS-91053` („Missing API declaration“):** Apple vermisst ein
  Privacy Manifest. Schick mir den Text der Mail, dann ergänze ich
  `PrivacyInfo.xcprivacy` mit genau den genannten Gründen.
- **„No pubspec.yaml above …“:** fastlane muss aus `gymfy/ios` gestartet
  werden.
