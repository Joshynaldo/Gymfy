# Datenschutzerklärung — Gymfy

**Stand: 23. Dezember 2026**

*English version: privacy-policy.html*

Gymfy ist ein Trainingstagebuch für Android und iPhone. Es hat kein Konto,
keinen Server und keine Internetverbindung.

## Kurz gesagt

**Nichts, was du in Gymfy einträgst, verlässt dein Handy, solange du es nicht
selbst irgendwohin schickst.** Die App enthält keinerlei Netzwerkcode — auf
Android hat sie nicht einmal die Internet-Berechtigung —, sie kann deine Daten
also gar nicht hochladen. Die
einzigen Wege, auf denen Daten die App verlassen, stehen unten unter „Wann
Daten die App verlassen“, und jeden davon startest oder aktivierst du selbst.

## Was Gymfy speichert, und wo

Alles, was du loggst oder importierst — Trainings, Sätze, Gewichte, Übungen,
Notizen, Körpermaße, Fortschrittsfotos, dein Name, Körpergewicht, Größe und
Geburtsjahr — wird in eine Datenbank im privaten
Speicher der App auf deinem Gerät geschrieben. Andere Apps können sie nicht
lesen. Gymfy überträgt sie nie. Andere Apps sehen nur, was du ihnen selbst
gibst: was du über Health Connect teilst, die Dateien und Bilder aus „Wann
Daten die App verlassen“ und die Live-Trainingsdaten, die die Gymfy-Uhr-App
anzeigt. All das ist unten beschrieben.

Es gibt kein Benutzerkonto, keine Anmeldung, und es wird keinerlei Kennung für
dich angelegt.

## Was Gymfy *nicht* tut

- Keine Analyse, keine Telemetrie, keine Nutzungsstatistik
- Keine Absturzberichte
- Keine Werbung und keine Werbe-IDs
- Keine Drittanbieter-SDKs, die Daten erheben
- Kein Tracking über Apps oder Websites hinweg
- Kein Verkauf und keine Weitergabe von Daten an irgendwen

## Berechtigungen, und wofür jede da ist

Auf dem iPhone fragt Gymfy nur nach Benachrichtigungen und, wenn du ein Bild
hinzufügst, nach deinen Fotos. Beim Start ausführen, Health Connect und die
Uhr-App gibt es nur auf Android.

**Benachrichtigungen** — damit der Pausentimer dich ans Ende einer Satzpause
erinnern kann, auch wenn du in einer anderen App bist oder der Bildschirm aus
ist, und für die Trainingsbenachrichtigung. Während ein Training läuft, zeigt
sie den Namen des Trainings, die Übung, den aktuellen Satz, Gewicht und
Wiederholungen des nächsten Satzes und den Pausen-Countdown, dazu Buttons, um
diesen Satz zu loggen, 30 Sekunden hinzuzufügen oder die Pause zu
überspringen. Sie erscheint auch auf dem Sperrbildschirm — außer du hast
Android so eingestellt, dass vertrauliche Benachrichtigungsinhalte dort
ausgeblendet werden. Dann zeigt der gesperrte Bildschirm nur „Laufendes
Training“ und den Countdown, ohne Buttons. Ab Android 16 kann das Handy sie
zusätzlich als Live-Meldung zeigen, zum Beispiel als kleinen Countdown in der
Statusleiste. Die Trainingsbenachrichtigung kannst du unter Einstellungen →
Pausentimer ausschalten. Die App fragt nach der Berechtigung, wenn du ein
Training startest oder zum ersten Mal einen Timer startest. Lehnst du ab,
funktioniert die App trotzdem; du siehst den Countdown dann nur auf dem
Bildschirm.

**Live-Aktivität (iPhone, ab iOS 17)** — auf dem iPhone erscheint das laufende
Training stattdessen als Live-Aktivität: auf dem Sperrbildschirm und, falls
dein iPhone eine hat, in der Dynamic Island. Sie zeigt dasselbe und hat
dieselben Buttons, und sie ist auch sichtbar, während das iPhone gesperrt ist.
Gymfy erstellt und aktualisiert sie auf dem iPhone selbst; dafür wird nichts an
Apple oder sonst jemanden geschickt. Ausschalten kannst du sie unter
Einstellungen → Pausentimer oder für Gymfy in den Einstellungen des iPhones.

**Beim Start ausführen** (`RECEIVE_BOOT_COMPLETED`) — damit eine bereits
geplante Pausen-Erinnerung einen Neustart des Handys mitten im Training
übersteht. Ansonsten läuft Gymfy nicht im Hintergrund.

**Fotos** — nur wenn du ein Fortschrittsfoto oder ein Bild zu einer eigenen
Übung hinzufügst, und nur für das Bild, das du auswählst. Das gewählte Bild
wird in den privaten Speicher der App kopiert, damit es in Gymfy bleibt, auch
wenn du das Original später aus deiner Galerie löschst. Fotos werden nie
hochgeladen. Gymfy öffnet nie die Kamera.

**Health Connect — Training schreiben, Gewicht lesen** — nur wenn du Health
Connect in den Einstellungen einschaltest, und jede nur für ihren eigenen
Schalter. Siehe Health Connect unten.

## Wann Daten die App verlassen — immer, weil du es willst

Diese Funktionen können Daten vom Gerät bringen. Jede startest du selbst —
automatische Backups, indem du sie einschaltest, die Uhr, indem du die
Gymfy-Uhr-App installierst — und das Ergebnis geht nur dorthin, wohin du es
schickst: in eine Datei, die du speicherst, einen Ordner, den du wählst, eine
App, die du aussuchst, oder die Uhr, die du gekoppelt hast.

**Export** (Einstellungen → Daten → Daten exportieren) schreibt deine
geloggten Daten in eine CSV- oder JSON-Datei an einem Ort, den du wählst.
Wohin die Datei danach geht, entscheidest du.

**Backup** (Einstellungen → Daten → Backup & Wiederherstellung) schreibt alles
aus Gymfy — jeden geloggten Eintrag, deine Einstellungen, deine
Fortschrittsfotos und die Bilder deiner eigenen Übungen — in eine
Backup-Datei. „Backup speichern“ schreibt sie an einen Ort, den du wählst. Das
automatische Backup ist aus, bis du es einschaltest. Dann schreibt es
wöchentlich oder nach jedem Training eines in einen Ordner, den du wählst, und
behält dort die zehn neuesten. Backup-Dateien sind nicht verschlüsselt: Jeder
und jede App, die den Ordner öffnen kann, in dem sie liegen, kann sie lesen,
und wohin sie danach gehen, entscheidest du. Liegen sie in einem Ordner, den
eine andere App mit der Cloud synchronisiert, lädt diese App sie hoch. Eine
Wiederherstellung liest eine Backup-Datei, die du auswählst; die
Health-Connect-Schalter gehören zu diesem Handy und werden nie aus einem
Backup übernommen.

**Plan teilen** exportiert einen Trainingsplan als Datei oder PDF über das
Teilen-Menü des Systems. Er enthält nur den Plan — keine geloggten Sätze,
Maße oder Fotos.

**Rückblick teilen** (der Teilen-Button bei einem Monatsrückblick oder beim
Trainingsjahr) macht aus diesem Rückblick ein Bild und gibt es an die App
weiter, die du im Teilen-Menü auswählst. Das Bild zeigt, was der Rückblick
zeigt: die Zahl der Trainings, das bewegte Volumen, die Trainingszeit, die
Trainingstage und die längste Serie, die wichtigsten Übungen, Rekorde und die
am meisten trainierten Muskeln, jeweils im Vergleich zum Zeitraum davor. Sonst
wird nichts angehängt. Wo Teilen nicht möglich ist, bietet Gymfy an, das Bild
stattdessen an einem Ort deiner Wahl zu speichern.

**Wear-OS-Uhr** (nur Android) — nur wenn du die Gymfy-Uhr-App auf einer Uhr installierst,
die mit deinem Handy gekoppelt ist. Während ein Training läuft, schickt das
Handy der Uhr den Namen des Trainings, die aktuelle Übung, den aktuellen Satz
und wie viele Sätze du schon geloggt hast, Gewicht und Wiederholungen des
nächsten Satzes und den Pausen-Countdown. Die Uhr schickt zurück, welche
Buttons du drückst und welche Sätze du loggst. Sonst geht nichts an die Uhr:
kein Verlauf, keine Maße, keine Fotos. Das läuft über Googles Wearable Data
Layer, einen Teil der Google-Play-Dienste auf Handy und Uhr, nicht über Gymfy
selbst, das weiterhin keine Internet-Berechtigung hat. Sind Handy und Uhr per
Bluetooth verbunden, gehen die Daten direkt zwischen beiden hin und her. Sind
sie es nicht, leitet Google sie Ende-zu-Ende-verschlüsselt über seine eigenen
Server. Für die Google-Play-Dienste gilt Googles eigene Datenschutzerklärung.
Um das zu beenden, deinstalliere die Gymfy-Uhr-App.

**Feedback senden** (Hilfe → Feedback senden) öffnet *deine* Mail-App mit
einem Entwurf. Gymfy verschickt ihn nicht; du liest ihn, bearbeitest ihn und
schickst ihn selbst ab. Der Entwurf enthält genau zwei technische Zeilen — die
App-Version und deine Android-Version — und sagt das auch auf dem Bildschirm.
Du kannst sie vor dem Senden löschen. Persönliche Daten aus der App werden
nicht angehängt. Schickst du die Mail ab, erhält der Entwickler deine
Nachricht und deine E-Mail-Adresse, nutzt sie nur, um dir zu antworten und
das Gemeldete zu beheben, und bewahrt sie nicht länger auf, als das dauert.
Das Postfach ist ein Gmail-Konto, die Mail wird also bei Google gespeichert.

## Import

Ein Import (Mehr → Verlauf importieren) liest eine CSV-Datei, die du auf
deinem Gerät auswählst. Die Datei wird auf dem Handy ausgewertet, nichts wird
hochgeladen.

## Health Connect (Android, optional)

Health Connect ist Androids Speicher für Gesundheits- und Fitnessdaten auf
deinem Handy. Gymfy liest dort nur oder schreibt dort nur hinein, wenn du das
unter Einstellungen → Health Connect einschaltest. Es gibt zwei Schalter,
beide aus, bis du sie einschaltest, und jeder fragt Health Connect nach seiner
eigenen Berechtigung.

**Trainings eintragen** (Berechtigung: Training schreiben). Wenn du ein
Training abschließt, schreibt Gymfy eine Trainingseinheit in Health Connect:
den Typ „Krafttraining“, Start- und Endzeit und den Namen des Trainings. Sonst
nichts — keine Sätze, Gewichte, Wiederholungen, Notizen, Maße oder Fotos.
Trainings, die du abgeschlossen hast, bevor du das eingeschaltet hast, werden
nur eingetragen, wenn du auf „Frühere Trainings eintragen“ tippst. Ein
Training, dessen Dauer nie erfasst wurde (manche importierten), wird nicht
eingetragen. Solange das Eintragen eingeschaltet ist, löscht Gymfy beim
Löschen eines Trainings auch die Einheit, die es dafür eingetragen hat.

**Körpergewicht übernehmen** (Berechtigung: Gewicht lesen). Wenn du Gymfy
öffnest oder dorthin zurückkehrst, liest die App die Gewichtswerte der letzten
30 Tage (weiter zurück, wenn du Gymfy länger nicht geöffnet hast) und
übernimmt sie in deine Körpermaße: einen pro Tag, die erste Messung des
Tages, und nur an Tagen, an denen du selbst kein Gewicht eingetragen hast. Ein
selbst eingetragenes Gewicht wird nie ersetzt, ein Wert, den du danach änderst
oder löschst, bleibt so, und derselbe Eintrag wird nie zweimal übernommen.
Sonst liest Gymfy nichts aus Health Connect.

**Es bleibt auf deinem Gerät.** Gymfy liest und schreibt Health Connect über
Android auf dem Handy selbst; die App hat weiterhin keinen Internetzugang und
schickt nichts irgendwohin. Andere Apps, denen *du* erlaubst, Trainingsdaten
aus Health Connect zu lesen, sehen die Trainings, die Gymfy dort eingetragen
hat. Was sie damit tun, regeln ihre eigenen Datenschutzerklärungen.

**Beenden und löschen.** Schaltest du einen der Schalter aus, hört Gymfy
sofort auf. Um die Berechtigungen zu entziehen oder zu löschen, was Gymfy
eingetragen hat, tippe in Gymfys Einstellungen auf „In Health Connect
verwalten“, oder öffne Health Connect selbst (ab Android 14 in den
Android-Einstellungen) und wähle Gymfy. Bereits eingetragene Trainings
bleiben in Health Connect, wenn du das Eintragen ausschaltest oder Gymfy
deinstallierst, bis du sie dort löschst. Eine Wiederherstellung aus einem
Backup schaltet keinen der beiden Schalter ein: Beide behalten die
Einstellung, die sie auf diesem Handy haben. Trainings, die Gymfy dort
eingetragen hat und die das wiederhergestellte Backup nicht enthält, werden
beim nächsten Eintragen aus Health Connect gelöscht, so als hättest du sie in
Gymfy gelöscht. Bereits übernommene Gewichtswerte sind Teil deiner Körpermaße
in Gymfy und können dort gelöscht werden.

## Deine Daten löschen

Wenn du Gymfy deinstallierst, werden die Datenbank und alle Fotos darin
gelöscht. Übrig bleiben nur die Kopien, die du selbst gemacht hast — Exporte,
Backup-Dateien und geteilte Pläne oder Rückblicke — und Trainings, die du in
Health Connect hast eintragen lassen. Die bleiben dort, bis du sie löschst
(siehe Health Connect oben). Gymfy hat nirgends eine Kopie, es gibt also
nichts anzufordern und niemanden, bei dem man es anfordern könnte. Einzelne
Einträge kannst du jederzeit in der App löschen.

Weil es keinen Server gibt, **wird nichts für dich gesichert**. Auf Android
nimmt sich Gymfy außerdem aus Androids eigener Sicherung heraus: Seine Daten
werden weder in dein Google-Konto kopiert noch mitgenommen, wenn du ein neues
Handy vom alten aus einrichtest. Um eine Kopie zu behalten oder auf ein neues
Handy umzuziehen, speichere eine Backup-Datei (siehe Backup oben) und stelle
sie dort wieder her.

**Auf dem iPhone** ist das anders: Wie die Daten jeder App gehören auch Gymfys
Daten zu deinem iPhone-Backup — in iCloud oder auf deinem Computer —, wenn du
das eingeschaltet hast. Apple speichert und verschlüsselt dieses Backup; Gymfy
hat keinen Zugriff darauf. Stellst du es auf einem neuen iPhone wieder her,
kommen Gymfys Daten mit, und wenn du Gymfy löschst, bleiben sie in Backups,
die vorher entstanden sind.

## Deine Rechte

Die einzigen personenbezogenen Daten, die je beim Entwickler ankommen, sind
eine Feedback-Mail, die du selbst abgeschickt hast. Dafür hast du die Rechte
aus der DSGVO: Auskunft darüber, was über dich gespeichert ist, Berichtigung
und Löschung, Einschränkung der Verarbeitung und Widerspruch gegen sie, und
die Herausgabe in einem nutzbaren Format. Schreib dafür an die Adresse unten.
Du kannst dich außerdem bei einer Datenschutz-Aufsichtsbehörde beschweren.

## Kinder

Gymfy richtet sich nicht an Kinder unter 13 Jahren und erhebt von niemandem
Daten.

## Änderungen dieser Erklärung

Sollte eine künftige Version von Gymfy jemals etwas erheben, wird diese Seite
aktualisiert, bevor diese Version erscheint, und die Änderung steht in den
Versionshinweisen, statt stillschweigend zu passieren.

## Verantwortlicher und Kontakt

Gymfy wird von Joshua Mitry entwickelt und veröffentlicht, der im Sinne der
Datenschutz-Grundverordnung (DSGVO) für die App verantwortlich ist. Fragen zu
dieser Erklärung oder zu deinen Daten gehen an gymfy.dev@gmail.com.
