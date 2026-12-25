# MSwitch 8.0.23 Beta für FHEM

**Release 25.12.2026 · Datenstruktur V6.3**

Level-8-Einzel- und Gesamttests mit frei wählbarer Laufzeit von 60 bis 86400 Sekunden (1 Minute bis 24 Stunden). Während der Konfigurationsprüfung bleibt die MSwitch-Bedienung gesperrt; in der anschließenden Laufzeitbeobachtung sind normale Set-Befehle wieder möglich, die Konfiguration bleibt geschützt. Mobile Config-/Debug-Ansicht verbessert, Benachrichtigungen an fehlende JavaScript-Empfänger und DOM-Elemente abgesichert.

Aktuelle Änderungen: [CHANGED](CHANGED). Der nachfolgende Handbuchteil entspricht in Teilen noch dem Stand vom 21.12.2026.

Vor dem Wechsel ein vollständiges MSwitch-Backup erstellen und die FHEM-Konfiguration speichern. Diese Beta kann Fehler enthalten. Für die Rückkehr zu Versionen vor 7.5 ist ein passendes Backup erforderlich.

## Beta installieren oder aktualisieren

In der FHEM-Befehlszeile ausführen und den Abschluss des Updates abwarten.

```
update all https://raw.githubusercontent.com/Byte009/Fhem-MSwitch-Beta/master/controls_mswitch.txt
```

Danach FHEM neu starten und die Browseransicht neu laden. Ein vorhandenes `MSwitch_Config` übernimmt die aktualisierte Vorlage automatisch. Persönliche Einstellungen bleiben erhalten. Ohne Config-Device wird keines angelegt.

Eine neuere, kompatible Beta-Vorlage kannst du über **Vorlage aktualisieren** separat übernehmen. Diese Schaltfläche erscheint nur bei einer passenden neuen Vorlage. Für ein Modulupdate öffnest du **Modulversion**. Dort stehen die Änderungen zur jeweils angebotenen neueren Version.

Unter **Modulversion** lassen sich Normal (7.x) und Beta (8.x) prüfen und nach Bestätigung installieren. Das gilt auch für eine gleiche oder ältere Versionsnummer. Die Schilde zeigen die verfügbaren Versionen. Der installierte Zweig ist fett markiert. Grün bedeutet aktuell, Rot zeigt ein Update für diesen Zweig an. Blau kennzeichnet den anderen Zweig und Grau eine ausstehende oder fehlgeschlagene Abfrage.

## Neuerungen in 8.0.4

- Beim Backup mit anschließendem Löschen werden Config-Devices unabhängig vom Namen geschützt; gelöscht wird erst nach erfolgreicher Sicherung.

## Neuerungen in 8.0.3

- Das automatische Shutdown-Backup öffnet das Vorgangsprotokoll nicht mehr.

## Neuerungen in 8.0.2

- Der Vorlagen-Wizard enthält ein integriertes, durchsuchbares deutschsprachiges Template-Handbuch mit Sprachreferenz und kopierbaren Beispielen.
- Die Vorlagenauswahl und der Template-Editor wurden optisch überarbeitet.
- Der Geräteassistent bietet zusätzlich die Betriebsart Dummy; die optionalen Einstellungen im ersten Schritt wurden entfernt.
- Der bisherige PRECONF-Import im Wizard entfällt; der eigenständige Get-Befehl bleibt erhalten.
- Die Datenstruktur bleibt bei V6.3.

## Anwenderhandbuch

**Automatisierung, Schaltung und Verarbeitung von Ereignissen in FHEM**

Modulstand 8.0.4 · Datenstruktur V6.3 · Moderne Weboberfläche

Dieses Handbuch richtet sich an Anwender von MSwitch – vom ersten Schaltvorgang bis zur umfangreichen Automatisierung. Es beschreibt die Bedienung und die verfügbaren Funktionen, einschließlich der nur über Attribute zugänglichen Möglichkeiten. Programmierkenntnisse sind für den Einstieg nicht erforderlich.

## 1. Was ist MSwitch?

MSwitch ist ein universelles Automatisierungsmodul für FHEM. Ein MSwitch kann Ereignisse anderer Geräte auswerten, selbst als virtuelles Gerät dienen, zeitgesteuert Aktionen auslösen und mehrere Geräte in Abhängigkeit von Bedingungen schalten.

Statt für jede Aufgabe einzelne Notifys, Zeitgeber und Hilfsgeräte anzulegen, lassen sich viele dieser Bausteine in einem MSwitch zusammenfassen. Die Konfiguration erfolgt überwiegend über die eigene FHEMWEB-Oberfläche. Für anspruchsvollere Aufgaben stehen zusätzliche Attribute, Variablen, Berechnungen und freie FHEM- oder Perl-Befehle zur Verfügung.

Typische Einsatzgebiete:

- Licht bei Bewegung, Dunkelheit oder einem Tastendruck schalten.
- Heizungen, Rollläden und Verbraucher anhand von Messwerten, Uhrzeiten oder Zuständen steuern.
- Ausschaltverzögerungen, zeitlich versetzte Abläufe und wiederkehrende Aufgaben einrichten.
- Mehrere Ereignisse erkennen, auswerten und unterschiedlichen Aktionen zuordnen.
- Sensorwerte glätten, Differenzen berechnen und steigende oder fallende Tendenzen erkennen.
- Individuelle Bediengeräte, Sollwertgeber und virtuelle Schalter erstellen.
- Vorherige Gerätezustände sichern und später wiederherstellen.
- Daten aus externen HTTP-Schnittstellen in FHEM-Readings übernehmen.

Die Grundidee ist immer dieselbe: **Auslöser → Bedingung → Aktion**, optional ergänzt um Zeitsteuerung und weitere Verarbeitung.

| Begriff | Erklärung |
|---|---|
| Gerät / Device | Eine Definition in FHEM, beispielsweise ein Taster, eine Lampe, ein Sensor oder ein MSwitch. |
| Reading | Ein Wert eines Gerätes, z. B. temperature, state, pct oder desired-temp. |
| Event | Die von FHEM erzeugte Meldung über einen Vorgang oder Wert. Nicht jede Reading-Aktualisierung muss ein Event erzeugen. |
| Trigger | Ein Ereignis oder ein Zeitpunkt, der die Bearbeitung anstößt. |
| CMD1 und CMD2 | Zwei unabhängig konfigurierbare Befehlszweige. |
| Attribut | Eine Einstellung, mit der das Verhalten oder der Funktionsumfang des Gerätes angepasst wird. |
| Condition | Eine Bedingung, die wahr sein muss, damit ein Vorgang fortgesetzt wird. |
| ID | Kennzeichnung einer Gruppe von Befehlszeilen im Expertenmodus. |

## 2. Einen MSwitch anlegen und bedienen

In der FHEM-Kommandozeile beispielsweise:

```text
define MS_Test MSwitch
```

Der neu angelegte MSwitch erscheint in FHEM wie ein gewöhnliches Gerät. Öffne seine Detailansicht. Die anfängliche Betriebsart ist üblicherweise Notify; vorhandene globale MSwitch-Einstellungen können die Vorgaben beeinflussen.

Mit folgenden Befehlen lässt sich die Betriebsart bzw. der Expertenmodus auswählen:

```text
attr MS_Test MSwitch_Mode Full
attr MS_Test MSwitch_Expert 1
```

Eine Änderung der Betriebsart sollte bei einem noch leeren MSwitch erfolgen. Je nach Wechsel können Einstellungen, Readings und verfügbare Attribute entfallen. Insbesondere vor einer Umstellung auf Dummy eine Sicherung anlegen.

Für alle folgenden Beispiele gilt: MS_Test und die dargestellten Gerätenamen sind Platzhalter für die eigene Installation. Beispiele zunächst mit ungefährlichen virtuellen Geräten testen. Änderungen in der Detailansicht über die zugehörigen Speichern-Schaltflächen übernehmen. Anschließend die FHEM-Konfiguration wie gewohnt mit save sichern.

### Die vier Betriebsarten

| Modus | Arbeitsweise | Typischer Einsatz |
|---|---|---|
| Notify | Reagiert auf definierte Events oder Uhrzeiten und führt CMD1 oder CMD2 aus. Der Zustand lautet active oder inactive. | Reine Automatisierung ohne dauerhaften Ein-/Aus-Zustand. |
| Full | Vollwertiger virtueller Schalter mit on/off sowie getrennten Auslösern für Schaltvorgänge und für reine Befehlsausführung. | Beleuchtung, Heizungslogik, Anwesenheit oder komplexe Ablaufsteuerung. |
| Toggle | Vereinfacht das Umschalten. Beim passenden Auslöser wechselt der MSwitch zwischen on und off und führt den zugehörigen Zweig aus. | Ein Taster soll eine Funktion abwechselnd an- und ausschalten. |
| Dummy | Eigenes virtuelles Gerät mit konfigurierbaren Set-Befehlen und Readings. Optional reagiert es selbst auf seine Bedienbefehle. | Sollwertgeber, Betriebsartenwahl, zentrale Bediengeräte. |

Im passiven Dummy (MSwitch_Selftrigger_always = 0) stehen vor allem individuelle Werte und Befehle zur Verfügung. Beim aktiven Dummy (Wert 1) lassen sich eigene Bedienbefehle mit Automatisierungen verbinden. Ein aktiver Dummy kann damit die häufig benötigte Kombination aus einem FHEM-Dummy und einem Notify ersetzen.

### Normalmodus und Expertenmodus

Der Normalmodus zeigt die für gewöhnliche Automatisierungen erforderlichen Einstellungen. Der Expertenmodus (MSwitch_Expert = 1) bietet darüber hinaus unter anderem globale Trigger, Event-Verteilung, IDs, Prioritäten, Anzeigereihenfolge, Wiederholungen, Verzögerungsreadings, dynamische Setlisten und erweiterte Prüfoptionen.

Der Wechsel zwischen Normal- und Expertenansicht dient der Bedienung. Bereits eingerichtete Expertenaktionen werden nicht allein durch das Ausblenden der Felder aufgehoben. Vor dem Abschalten des Expertenmodus deshalb die Konfiguration überprüfen.

## 3. Die Weboberfläche

Die moderne Weboberfläche verwendet die Gestaltung der FHEM-Installation. Im Kopfbereich stehen der Gerätename und Informationen zu Version, Modus und Ansicht. Die eingebundene DeviceOverview zeigt die native FHEM-Gerätebedienung mit dessen Symbolen, Befehlen und Widgets, soweit die entsprechende Ansicht verfügbar ist.

| Bereich | Was lässt sich dort einstellen? |
|---|---|
| Auslöser | Auslösendes Gerät, Zeitsteuerung, Ereignisse erfassen oder eintragen, globale Bedingung, Triggerdetails. |
| Event-Verteiler | Im Expertenmodus: gezielte Umleitung eines Events auf einen Befehlszweig mit bestimmter ID. |
| Aktionen | Zielgeräte hinzufügen/entfernen, auszuführende Befehle, Bedingungen, Verzögerungen und Expertenoptionen. |
| Diagnose | Statusinformationen, Prüf- und Logfunktionen bei aktiviertem Debug-Modus. |

Befehlszweige und größere Bereiche lassen sich ein- und ausklappen. IDs werden farblich unterschieden und können als Filter verwendet werden. Die Filterung, das Einklappen und die Anzeigereihenfolge ändern lediglich die Darstellung; sie sind keine Schaltsperren.

MSwitch 8.0.4 verwendet die moderne Ansicht. Über MSwitch_Language wählst du eine installierte Sprachdatei für Oberfläche und Hilfe. Deutsch und Englisch sind enthalten. Technische Befehlsnamen und Gerätewerte bleiben unverändert.

MSwitch_Help = 1 blendet zusätzliche Hilfe-Buttons ein. Die zugehörigen Hilfetexte setzen die vorhandenen Hilfedateien voraus.

## 4. Die erste Automatisierung

### Ein Taster schaltet eine Lampe

Als ungefährliches Beispiel können zwei virtuelle FHEM-Geräte verwendet werden:

```text
define Taster_Test dummy
attr Taster_Test setList on:noArg off:noArg
define Lampe_Test dummy
attr Lampe_Test setList on:noArg off:noArg
define MS_Licht MSwitch
attr MS_Licht MSwitch_Mode Full
```

1. Öffne MS_Licht und wähle Taster_Test als auslösendes Gerät.
2. Betätige den Testtaster einmal mit on und einmal mit off. Übernimm die dabei angezeigten Events aus dem Eventmonitor in die Eventauswahl.
3. Ordne das on-Event dem Trigger „MSwitch einschalten und CMD1 ausführen“ zu. Ordne das off-Event dem Ausschalttrigger mit CMD2 zu.
4. Füge im Bereich Aktionen die Lampe_Test hinzu.
5. Stelle CMD1 auf on und CMD2 auf off.
6. Speichere die Triggerdefinition und die Aktionen. Teste beide Vorgänge über Taster_Test.

Nun führt jeder passende Tastendruck den zugeordneten Befehl aus. Im Full-Modus kann zusätzlich MS_Licht direkt per set MS_Licht on oder off geschaltet werden.

### Eine Ausschaltverzögerung ergänzen

Wähle für CMD2 eine Verzögerung von 60 Sekunden. Nach dem Ausschalttrigger bleibt Lampe_Test zunächst eingeschaltet und wird erst nach einer Minute ausgeschaltet. Soll ein erneuter Auslöser eine bestehende Verzögerung ersetzen, ist die Löschstrategie im Attribut MSwitch_Delete_Delays zu beachten. Ein Einschalttrigger löscht eine Verzögerung aus einem anderen Zweig nicht zwangsläufig.

## 5. Auslöser und Events

MSwitch reagiert auf die Events des ausgewählten Gerätes. Der typische Aufbau eines normalisierten Events ist Gerät:Reading:Wert, zum Beispiel:

```text
Sensor:temperature:22.5
Taster:state:on
Fenster:state:open
```

Die genaue Schreibweise hängt vom auslösenden FHEM-Gerät ab. Maßgeblich ist das Event, das MSwitch tatsächlich empfängt. Bei direkter Geräteauswahl werden Events in der Oberfläche teilweise ohne Gerätenamen angeboten; im globalen Modus muss der Gerätename Bestandteil der Zuordnung sein.

### Events erfassen und manuell hinzufügen

Im Eventmonitor lassen sich eingehende Events ansehen und in die Eventauswahlliste übernehmen. Ein Event kann vor dem Speichern bearbeitet oder direkt manuell eingetragen werden. Die Option zum automatischen Speichern eingehender Events ist beim Einrichten praktisch. Bei Geräten mit häufigen Messwertmeldungen sollte sie danach deaktiviert werden, damit die Eventauswahl nicht unnötig wächst.

Muster erlauben die Verarbeitung mehrerer Werte ohne einzelne Trigger für jeden möglichen Wert:

```text
Sensor:temperature:.*
Fenster:state:(open|tilted)
Dimmer:pct:.*[*>30]
```

Das erste Muster reagiert auf alle Werte des Readings temperature, das zweite auf open oder tilted, das dritte schränkt den numerischen Platzhalter auf Werte über 30 ein. In der Einzelgeräteauswahl gegebenenfalls den Gerätenamen weglassen. Die passende Schreibweise im Eventmonitor und in der Triggerprüfung kontrollieren. Reguläre Ausdrücke sind mächtig, können aber durch ein zu weit gefasstes Muster wesentlich mehr Events erfassen als beabsichtigt.

### Schalten oder nur Befehle ausführen

Im Full-Modus kann zwischen vier Auslöserarten gewählt werden.

| Auslöser | Wirkung |
|---|---|
| MSwitch on + CMD1 | Eigenen Zustand auf on setzen und CMD1 ausführen. |
| MSwitch off + CMD2 | Eigenen Zustand auf off setzen und CMD2 ausführen. |
| Nur CMD1 | Ersten Befehlszweig abarbeiten, ohne den eigenen Ein-/Aus-Zustand zu ändern. |
| Nur CMD2 | Zweiten Befehlszweig abarbeiten, ohne den eigenen Ein-/Aus-Zustand zu ändern. |

Diese Unterscheidung ist insbesondere dann wichtig, wenn ein MSwitch gleichzeitig als Schalter und zur Aktualisierung von Hilfswerten dienen soll. Doppelte bzw. widersprüchliche Trigger für dieselben Auslöserarten vermeiden.

### Globaler Trigger und Whitelist

Im Expertenmodus kann GLOBAL (all_events) statt eines einzelnen Gerätes gewählt werden. Damit kann ein MSwitch Ereignisse verschiedener FHEM-Geräte verarbeiten. Eine Whitelist grenzt die Geräte ein, beispielsweise:

```text
Taster_Flur|Taster_Kueche
TYPE=MQTT2_DEVICE
[$SELF:Sensorname]
```

Gerätenamen, FHEM-DevSpecs und unterstützte Reading-Bezüge erlauben eine gezielte Auswahl. Ein Reading im eigenen MSwitch kann als konfigurierbare Geräteauswahl dienen. GLOBAL möglichst nicht ohne Einschränkung einsetzen – sonst müssen sehr viele nicht benötigte Events verarbeitet werden.

MSwitch_Self steht für das eigene Gerät. no_trigger bedeutet, dass kein übliches externes Triggergerät eingerichtet ist; Zeitsteuerung oder manuelle Befehle sind je nach Modus weiterhin möglich.

### Event-Verteiler (Event Distributor)

Im Expertenmodus können eingehende Events direkt einer CMD-/ID-Kombination zugeordnet werden. So lassen sich weit mehr als zwei unterschiedliche Aufgaben in einem Gerät abbilden.

Beispiel: Ein Mehrfachtaster liefert drei unterscheidbare Events. Lege drei Aktionsgruppen mit ID 1, 2 und 3 an. Weise im Verteiler das erste Event CMD1/ID 1, das zweite CMD1/ID 2 und das dritte CMD1/ID 3 zu. Das jeweilige Event führt dann ausschließlich die entsprechend gekennzeichnete Gruppe aus. Der reguläre Triggerpfad wird für erfolgreich umgeleitete Events nicht zusätzlich durchlaufen.

## 6. Bedingungen

Eine Bedingung entscheidet, ob ein ausgelöster Vorgang ausgeführt werden darf. Ohne Bedingung gilt die entsprechende Prüfung als erfüllt.

Es gibt drei unterschiedliche Ebenen:

- Globale Auslösebedingung: filtert eingehende Events, bevor die normale Verarbeitung erfolgt.
- Bedingung direkt am Eventmuster: schränkt ein spezielles Event ein.
- Individuelle Schaltbedingung: entscheidet unabhängig für jede einzelne Aktion.

Eine globale Auslösebedingung gilt normalerweise nur für Events. Mit MSwitch_Condition_Time = 1 wird sie auch bei Zeittriggern angewendet.

### Werte vergleichen

Die folgenden Beispiele gehören in ein Bedingungsfeld der MSwitch-Oberfläche, nicht in die FHEM-Kommandozeile:

```text
[Sensor:temperature:d] < 21
[Fenster:state] eq "closed"
[Sensor:temperature:d] < 21 AND [Fenster:state] eq "closed"
[Lampe:state] ne "on"
[ReadingsAge:Sensor:temperature:99999] < 900
```

| Ausdruck | Bedeutung |
|---|---|
| == / != | Zahlen gleich / ungleich |
| > / < / >= / <= | Numerische Größenvergleiche |
| eq / ne | Texte gleich / ungleich |
| =~ / !~ | Reguläres Ausdrucksmuster erfüllt / nicht erfüllt |
| AND bzw. && | Beide Bedingungen müssen zutreffen. |
| OR bzw. &#124;&#124; | Mindestens eine Bedingung muss zutreffen. |
| ! | Negation |
| ( ... ) | Gruppierung zusammengehörender Teilbedingungen |

Bei Textwerten wie on, off oder closed unbedingt eq bzw. ne verwenden und den Vergleichstext in Anführungszeichen setzen. Für rein numerische Werte eignet sich insbesondere die Reading-Variante :d.

### Zeitbedingungen

```text
[07:00-22:00]
[22:00-06:00]
[07:00-20:00|12345]
[!07:00-20:00]
[07:00-20:00|!67]
```

Die Bedingungen gelten innerhalb bzw. außerhalb des angegebenen Zeitraums. 1 steht für Montag, 7 für Sonntag. 12345 beschränkt das Zeitfenster auf Montag bis Freitag. Ein Ausrufezeichen kehrt die Prüfung um.

Ein Zeitfenster ist keine Schaltzeit: Wenn um 07:00 Uhr kein Trigger auftritt, wird allein durch die Bedingung keine Aktion ausgelöst. Für eine tatsächliche Auslösung um 07:00 Uhr ist zusätzlich ein Zeittrigger erforderlich.

Weitere mögliche Abfragen sind isday / !isday, $we / !$we und FHEM-Zeitberechnungen wie sunset(). Die Bedingungsprüfung im Debug-Dialog hilft, dynamische Zeitangaben am eigenen System zu kontrollieren.

### Auf FHEM-Werte zugreifen

| Schreibweise | Ergebnis |
|---|---|
| [Gerät:Reading] | Inhalt eines Readings. |
| [Gerät:Reading:d] | Numerischer Inhalt eines Readings. |
| [$SELF:Reading] | Reading des eigenen MSwitch. |
| [ReadingsVal:Gerät:Reading:Standard] | Inhalt mit Rückfallwert. |
| [ReadingsNum:Gerät:Reading:Standard] | Numerischer Inhalt mit Rückfallwert. |
| [ReadingsAge:Gerät:Reading:Standard] | Alter in Sekunden. |
| [AttrVal:Gerät:Attribut:Standard] | Attributwert. |
| [InternalVal:Gerät:Internal:Standard] | Internal des Gerätes. |
| {Perl-Ausdruck} | Ergebnis eines eigenen Perl-Ausdrucks. |

Bei fehlenden Readings einen sinnvollen Rückfallwert wählen. Eine automatische Steuerung einer Heizung sollte beispielsweise bei fehlender Temperatur nicht unbemerkt einen fiktiven Messwert übernehmen.

## 7. Zeitsteuerung

Zeittrigger können unabhängig von Geräteereignissen verwendet werden. Öffne das Zeitfeld des gewünschten CMD-Zweiges in der Auslöserkonfiguration.

| Schlüssel | Bedeutung | Beispiel |
|---|---|---|
| TIME | Feste Uhrzeit | TIME=07:00 |
| REPEAT | Intervall innerhalb eines Zeitraums | REPEAT=00:15*07:00-22:00 |
| RANDOM | Zufälliger Zeitpunkt in einem Zeitfenster | RANDOM=18:00-20:00 |
| WDAY | Wochentage 1–7 | WDAY=1,2,3,4,5 |
| WEEKEND | FHEM-Wochenend-/Feiertagskontext | WEEKEND=1 |
| WEEK | Kalenderwochen oder gerade/ungerade Wochen | WEEK=even |
| CMONTH | Kalendermonate | CMONTH=12 |
| CDAY | Kalendertag, letzter oder gerade/ungerade Tage | CDAY=1,15,lastday |
| DATE | Genaues Datum oder Datum mit Platzhaltern | DATE=24.12.* |
| ID | Befehls-ID(s) im Expertenmodus | ID=2 |
| ARG | Wert, der an die Aktion übergeben wird | ARG=50 |

Pro Zeile nur TIME, REPEAT oder RANDOM verwenden. Weitere Einschränkungen werden mit | angehängt. Alle angegebenen Filter müssen zutreffen. Mehrere unabhängige Zeitdefinitionen im Editor in separaten Zeilen eintragen; in der gespeicherten Schreibweise werden sie durch [NEXTTIMER] getrennt.

```text
TIME=06:30|WDAY=1,2,3,4,5
TIME=08:30|WEEKEND=1
REPEAT=00:30*08:00-20:00
RANDOM=18:30-21:00
TIME=18:00|DATE=24.12.*|ID=2|ARG=50
```

Damit lassen sich z. B. Rollläden an Werktagen früher öffnen, regelmäßige Abfragen nur am Tag ausführen oder eine Anwesenheitssimulation mit wechselnden Schaltzeiten erstellen.

REPEAT verwendet Stunden und Minuten. Nie das Intervall 00:00 eingeben. Zeitblöcke über Mitternacht im Zweifelsfall in zwei Zeitdefinitionen aufteilen. Bei dynamischen Uhrzeiten sowie bei Feiertagen und Zeitumstellung den nächsten berechneten Timer kontrollieren.

Die Zeitsteuerung kann unabhängig von anderen Auslösern mit set MS_Test timer off deaktiviert und mit timer on wieder aktiviert werden. reload_timer berechnet die Zeittrigger neu; active_timer show zeigt anstehende Timer und Verzögerungen.

## 8. Aktionen und Befehlszweige

Im Bereich Aktionen werden die zu schaltenden Geräte ausgewählt und hinzugefügt. MSwitch ermittelt dafür die vorhandenen FHEM-Set-Befehle. Die angebotenen Befehle können über Attribute erweitert bzw. die Geräteliste eingegrenzt werden.

Für jedes Zielgerät lassen sich CMD1 und CMD2 getrennt konfigurieren: Befehl, Argument, Schaltbedingung, Zeitsteuerung sowie gegebenenfalls weitere Expertenoptionen. Ein nicht benötigter Zweig wird auf no_action belassen. Mehrere Zeilen können dasselbe Gerät mit unterschiedlichen Befehlen ansprechen.

### Freie Befehle (FreeCmd)

Mit FreeCmd oder der angebotenen freien Befehlsoption lassen sich auch individuell formulierte FHEM-Befehle eingeben:

```text
set Lampe on
set Dimmer pct [Sensor:brightness:d]
```

Auch ein Perl-Ausdruck oder ein Perl-Block ist möglich, wenn er vollständig in geschweifte Klammern eingebettet ist:

```perl
{ fhem("set Lampe on") }
```

Bei Freitext immer das erwartete Eingabefeld beachten: Ein gewöhnliches Geräteargument ist kein vollständiger FHEM-Befehl. In FreeCmd lässt sich entweder eine FHEM-Befehlsfolge oder ein Perl-Block eingeben; beide Schreibweisen nicht unkontrolliert vermischen. Die Möglichkeit, Perl-Code zu verwenden, erlaubt den Zugriff auf FHEM-Funktionen und hat dieselben Auswirkungen wie dessen sonstige Ausführung in FHEM.

### Priorität, ID und Anzeigereihenfolge

| Einstellung | Wirkung |
|---|---|
| Priorität | Legt die tatsächliche Abarbeitungsreihenfolge fest. Niedrigere Zahlen werden zuerst berücksichtigt. |
| ID | Gruppiert Aktionen für gezielte Ausführung. Standardaktionen ohne besondere ID werden gewöhnlich der ID 0 zugeordnet. |
| Anzeigereihenfolge | Sortiert lediglich die dargestellten Aktionszeilen. |
| Anzeige verbergen / ID-Filter | Blendet Zeilen aus, ohne sie zu deaktivieren. |
| Abbruch nach Ausführung | Beendet die Bearbeitung der weiteren Befehle, wenn die betreffende Aktion zur Ausführung gelangt. Sinnvoll zusammen mit Prioritäten. |

Beispiel: Bei einer Sicherheitsprüfung soll zuerst ein Warnbefehl ausgeführt und die nachfolgenden Befehle übersprungen werden, wenn seine Fehlerbedingung zutrifft. Dazu wird der Warnaktion eine niedrige Priorität und „Abbruch nach Ausführung“ gegeben.

Mit positiven IDs können Befehlsgruppen unabhängig voneinander ausgelöst werden – etwa über den Event-Verteiler, Timer mit ID oder den Befehl set MS_Test exec_cmd_1 ID 2. Eine ID ist keine Zeitangabe und keine Priorität.

### Verzögerte Ausführung

Eine Aktion kann sofort, nach einer relativen Anzahl Sekunden oder zu einer absoluten Uhrzeit ausgeführt werden.

```text
60
00:02:30
[Timerwerte:Wartezeit]
```

Das konkrete Zeitfeld und die Auswahl der Zeitsteuerung entscheiden, ob die Angabe als Dauer oder Uhrzeit behandelt wird. Relative und absolute Zeitinterpretation nicht verwechseln. In einem FreeCmd- oder Zeitfeld sind je nach Option auch passende Reading-Bezüge und Perl-Ausdrücke möglich.

Für verzögerte Befehle sind drei Arten der Bedingungsprüfung verfügbar:

- Bedingung nur sofort prüfen: Zum Zeitpunkt des Auslösers entscheiden.
- Bedingung erst vor Ausführung prüfen: Bei Ablauf der Verzögerung entscheiden.
- Bedingung sofort und vor Ausführung prüfen: Beide Prüfungen müssen erfolgreich sein.

Beispiel: Ein Bewegungsmelder löst eine verzögerte Abschaltung aus. Vor der Abschaltung soll geprüft werden, ob die Lampe tatsächlich noch ausgeschaltet werden darf. Hier ist eine erneute Bedingungsprüfung sinnvoll.

Im Expertenmodus kann eine Verzögerung einen Ident-Namen erhalten. MSwitch stellt dann je nach Konfiguration Informationen zum letzten Delay und einen Countdown als Reading bereit. Mit MSwitch_Delay_Count und MSwitch_Format_Lastdelay lassen sich Aktualisierungsintervall und Anzeigeformat einstellen.

### Vorhandene Verzögerungen löschen

| MSwitch_Delete_Delays | Verhalten |
|---|---|
| 0 | Bereits geplante Verzögerungen bleiben bestehen. |
| 1 | Bestehende Verzögerungen der erneut bearbeiteten Aktionszeile löschen. |
| 2 | Zum entsprechenden Event-Indikator gehörende Verzögerungen löschen. |
| 3 | Gerätebezogene Verzögerungen löschen. |
| 4 | In der Attributauswahl vorhanden; im aktuellen zentralen Ausführungspfad keine eindeutig belegte zusätzliche Löschstrategie. |

Mehrere Aktionszeilen für dasselbe Gerät können voneinander unabhängige Verzögerungen besitzen. Für ein bewusstes Aufheben anstehender Verzögerungen steht del_delays zur Verfügung.

### Wiederholungen

Im Expertenmodus können eine Wiederholungsanzahl und ein Intervall angegeben werden. Damit ist es beispielsweise möglich, einen Befehl bei Bedarf mehrmals zu senden. Die Werte können auch aus Readings stammen. Die ursprüngliche Aktion und ihre Wiederholungen sind zu unterscheiden. Kontrolliere die geplanten Ausführungszeitpunkte insbesondere bei kurzen Intervallen. del_repeats löscht anstehende Wiederholungen.

### Geräte auch ohne eigene Toggle-Funktion umschalten

Aktiviere MSwitch_Extensions = 1. In der Gerätebefehlsauswahl wird die Erweiterung MSwitchtoggle angeboten. Sie schaltet anhand des vorhandenen Wertes zum jeweils nächsten konfigurierten Befehl weiter.

```text
[on,off]
[pct 25,pct 50,pct 100]:[25,50,100]:[pct]
```

Das zweite Beispiel durchläuft drei Helligkeitsstufen. Die erste Liste enthält die tatsächlichen Befehle, die zweite die zugehörigen Vergleichswerte und das letzte Feld den Namen des auszuwertenden Readings. Ist der aktuelle Wert nicht bekannt oder passt nicht zur Liste, zunächst mit dem tatsächlichen Gerät testen. Diese Funktion ist nicht mit der Betriebsart Toggle des MSwitch selbst zu verwechseln.

## 9. Variablen und dynamische Werte

Variablen ermöglichen allgemeine, wiederverwendbare Bedingungen und Befehle. So müssen Geräte- oder Wertnamen nicht überall fest eingetragen werden.

| Variable | Inhalt |
|---|---|
| $SELF | Name des eigenen MSwitch. |
| $EVTFULL | Vollständiges verarbeitetes Event. |
| $EVENT | Event im jeweiligen Aufrufkontext. |
| $EVTPART1 | Erster Eventteil, üblicherweise Gerätename. |
| $EVTPART2 | Zweiter Eventteil, üblicherweise Readingname. |
| $EVTPART3 | Dritter Eventteil, üblicherweise Readingwert. |
| $NAME | Kontextabhängig eigener MSwitch bzw. auslösendes Gerät, insbesondere bei freien Befehlen. |
| $ALIAS | Alias des auslösenden Gerätes bei entsprechender Befehlsersetzung. |
| $ARG | Übergebenes Argument, beispielsweise aus einem Zeittrigger oder gezielten ID-Aufruf. |
| $year, $month, $day | Jahr, Monat, Tag. |
| $hour, $min, $hms | Uhrzeitbestandteile bzw. aktuelle Uhrzeit. |
| $wday, $yday | Wochentag (Montag = 1) bzw. Tag des Jahres (0-basiert). |
| $time, $timestamp | Zeitwert bzw. Unix-Zeitstempel im jeweiligen Kontext. |
| $we | FHEM-Kontext für Wochenenden und Feiertage. |

Dynamische Readingbezüge in einer Aktion sind besonders bei verzögerten Befehlen wichtig. Ohne zusätzliche Kennzeichnung kann der Wert zum späteren Ausführungszeitpunkt ermittelt werden; mit :i wird in den entsprechenden Befehlsfeldern eine sofortige Ersetzung beim Bearbeiten der Aktion angefordert.

Beispiele:

```text
$EVTPART2 eq "temperature" AND $EVTPART3 > 23
[$SELF:Sollwert]
[Sensor:temperature:i]
```

Für Bedingungen und Befehle stehen nicht in jedem Feld genau dieselben Variablen zur Verfügung. Im integrierten Eingabeeditor können die dort angebotenen Variablen angezeigt werden. Die Debug-Prüfung hilft, die tatsächlich ersetzten Werte nachzuvollziehen.

## 10. Eventhistorie und Berechnungsfunktionen

MSwitch kann die letzten Werte von eingehenden Events speichern. Dadurch werden Vergleiche mit früheren Messwerten, eigene Schwellwertlogiken und Berechnungen möglich, ohne einen zusätzlichen Datenbank- oder Plotdienst einzurichten.

### Historie einschalten

```text
attr MS_Test MSwitch_Eventhistory 20
attr MS_Test MSwitch_Eventhistory_to_Reading 1
attr MS_Test MSwitch_Eventhistory_timestamp_to_Reading 1
attr MS_Test MSwitch_Eventhistory_realtime_to_Reading 1
```

MSwitch_Eventhistory bestimmt die maximale Anzahl gespeicherter Werte pro Reading. Die History-Readings sind optional; für die bloße Berechnung von Mittelwert, Differenz und Tendenz muss ihre Ausgabe nicht aktiviert sein.

| Reading / Bezug | Bedeutung |
|---|---|
| temperature_h0 | Der zuletzt gespeicherte Wert. |
| temperature_h1 | Der Wert unmittelbar davor. |
| temperature_h2 | Der drittneueste Wert usw. |
| temperature_h0_time | Zeitstempel des letzten gespeicherten Wertes. |
| temperature_h0_realtime | Datum und Uhrzeit in lesbarer Form. |
| [EVTPART3:h0] | Zugriff auf die Ereignishistorie in unterstützten Bedingungen. |

Im GLOBAL-Modus erhalten die exportierten History-Readings zusätzlich den Gerätenamen als Präfix. Bei einem normalen Einzelgeräte-Trigger wird nach Readingnamen gespeichert.

**Wichtig:** Nicht jedes vom Modul empfangene Event gelangt automatisch in die Funktionshistorie. Im aktuellen Quellcode wird der Wert gespeichert, wenn das Event einem regulären CMD- bzw. Schalttrigger zugeordnet wurde. Lege für die gewünschte Messreihe also einen passenden Trigger an, etwa Sensor:temperature:.* (oder temperature:.* in der Einzelgeräteauswahl). Auch über den Event-Verteiler können History-Werte gespeichert werden; bei einer erfolgreichen Umleitung werden die drei Berechnungsfunktionen in diesem Durchlauf jedoch übersprungen. Für deren zuverlässige Aktualisierung einen normalen Trigger verwenden. Weitere Filter, Wartezeiten und globale Bedingungen können Messwerte ausschließen.

Für MSwitch_Func_AVG, MSwitch_Func_DIFF und MSwitch_Func_TEND wird ein einzelnes Triggergerät empfohlen: Im GLOBAL-Modus ist der Verlauf gerätebezogen gespeichert, die drei Berechnungen greifen im untersuchten Stand hingegen auf den Readingnamen ohne Gerätezuordnung zu. Auch bei mehreren gleichnamigen Readings verschiedener Geräte ist keine saubere getrennte Berechnung garantiert.

Verwende numerische Readingwerte ohne Einheit, Leerzeichen oder Textzusätze. Die Berechnungen interpretieren Werte numerisch und speichern sie nach ihrer Eingangsreihenfolge, nicht nach festen Zeitintervallen. Gleiche Werte zählen nur dann mehrfach, wenn das Quellgerät tatsächlich entsprechende Events erzeugt.

### MSwitch_Func_AVG – gleitender Durchschnitt

Die Durchschnittsfunktion glättet beispielsweise Messwertschwankungen eines Temperatursensors. Sie bildet den arithmetischen Mittelwert aus den letzten N gespeicherten Werten.

Syntax: Readingname->Anzahl->Zielreading

```text
attr MS_Test MSwitch_Eventhistory 20
attr MS_Test MSwitch_Func_AVG temperature->5->TemperaturMittel
```

| Parameter | Erklärung |
|---|---|
| temperature | Name des Readings im eingehenden Event (EVTPART2). |
| 5 | Anzahl der zuletzt gespeicherten Werte, die berücksichtigt werden. |
| TemperaturMittel | Frei wählbarer Name des Ergebnisreadings im MSwitch. |

Beispielwerte in zeitlicher Reihenfolge: 20, 21, 22, 23, 24 °C.

(20 + 21 + 22 + 23 + 24) / 5 = 22

Das Reading TemperaturMittel enthält danach 22. Kommt ein weiterer Wert von 25 hinzu, werden nur die fünf neuesten Werte 21 bis 25 berücksichtigt; Ergebnis 23.

**Anlaufphase:** Der aktuelle Code ersetzt noch nicht vorhandene Werte durch 0 und teilt immer durch die konfigurierte Anzahl. Nach den ersten zwei Werten 20 und 21 beträgt das Ergebnis bei N = 5 daher 8,2 statt 20,5. Erst mit vollständig gefülltem Fenster ist der Mittelwert uneingeschränkt verwendbar. Die ältere Hilfedatei beschreibt dieses Verhalten anders. Für automatische Schaltungen eine gefüllte Historie bzw. ausreichend Messwerte abwarten.

Mehrere Regeln können gleichzeitig konfiguriert werden, durch Komma getrennt und ohne zusätzliche Leerzeichen:

```text
attr MS_Test MSwitch_Func_AVG temperature->5->Mittel5,temperature->20->Mittel20
```

Beispielbedingung nach der Anlaufphase:

```text
[$SELF:TemperaturMittel:d] > 24
```

Die Länge der Eventhistorie muss mindestens so groß sein wie die größte verwendete Fenstergröße. Anzahl 0 ist unzulässig.

### MSwitch_Func_DIFF – Differenz zum früheren Wert

Diese Funktion eignet sich, um Änderungen eines Messwertes zu erkennen. Sie berechnet den aktuellen gespeicherten Wert minus einen früheren Wert.

Syntax: Readingname->Historienindex->Zielreading

```text
attr MS_Test MSwitch_Func_DIFF temperature->3->TemperaturDifferenz
```

Index 0 bezeichnet den neuesten Wert, 1 den vorherigen, 2 den vorvorherigen usw. Im gezeigten Beispiel wird drei Messungen zurück verglichen. Dazu werden insgesamt mindestens vier Werte benötigt.

| Historienindex | 0 | 1 | 2 | 3 |
|---|---|---|---|---|
| Messwert °C | 25 | 24 | 23 | 22 |

25 − 22 = 3. TemperaturDifferenz enthält 3. Ein negatives Ergebnis bedeutet, dass der aktuelle Wert niedriger als der Vergleichswert liegt. Fehlt der Vergleichswert, wird das Ergebnisreading in diesem Durchlauf nicht aktualisiert; ein älteres Reading kann also stehen bleiben.

Beispiel für einen Temperaturabfall über drei Messintervalle:

```text
[$SELF:TemperaturDifferenz:d] < -2
```

Die Differenz bezieht sich auf eine Anzahl eingegangener Werte, nicht unmittelbar auf Minuten oder Sekunden. Für Änderungen pro Zeitspanne sind entsprechend regelmäßige Messintervalle oder eine eigene Zeitberechnung notwendig. Auch mehrere DIFF-Regeln lassen sich durch Komma trennen.

### MSwitch_Func_TEND – Tendenz eines Messwertes

Die Tendenzfunktion vergleicht zwei aufeinanderfolgende Gruppen von Messwerten miteinander. Sie reagiert damit weniger empfindlich auf einzelne Ausreißer als ein direkter Vergleich zweier Einzelwerte.

Syntax: Readingname->Gruppengröße->Schwelle->Readingpräfix[->MaxCheck]

```text
attr MS_Test MSwitch_Func_TEND temperature->4->0.5->TemperaturTrend
```

Vier neue Werte werden mit vier älteren verglichen. Für dieses Beispiel muss die Historie mindestens acht vollständige Werte enthalten.

| Gruppe | Werte °C | Mittelwert |
|---|---|---|
| Ältere vier Werte | 20, 20, 21, 21 | 20,5 |
| Neueste vier Werte | 21, 22, 22, 23 | 22,0 |

22,0 − 20,5 = +1,5. Weil der Betrag mindestens 0,5 beträgt, wird eine steigende Tendenz erkannt.

Die Funktion erzeugt mehrere Readings, deren Name mit dem selbst gewählten Präfix beginnt:

| Reading bei Präfix TemperaturTrend | Inhalt |
|---|---|
| TemperaturTrend_change | changed bei Erreichen der Schaltschwelle bzw. no_change darunter. |
| TemperaturTrend_direction_tendenz | Zuletzt als ausreichend erkanntes up oder down. |
| TemperaturTrend_direction_real | Aktuell ermittelte Richtung up, down oder no_change. |
| TemperaturTrend_direction_value | Vorzeichenbehaftete Differenz der verglichenen Mittelwerte. |
| .TemperaturTrend_max / .TemperaturTrend_min | Intern gespeicherte obere und untere Vergleichswerte für die Verlaufsauswertung. |

Im gerechneten Beispiel stehen die Richtungsreadings auf up und direction_value auf 1,5. Bei einer Differenz von beispielsweise −0,2 und einer Schwelle 0,5 ist die reale Richtung down, change wird no_change und die zuletzt bestätigte Tendenz kann up bleiben.

Die Schaltschwelle gilt für den **Betrag** der Differenz, also sowohl für positive als auch negative Änderungen. Im aktuellen Stand reicht das Erreichen der Schwelle (größer oder gleich); die Funktion ist nicht zuverlässig auf genau ein Event bei einer Richtungsumkehr begrenzt. Das Reading changed kann bei aufeinanderfolgenden Berechnungen erneut gesetzt werden, auch wenn die Richtung gleich bleibt. Wer ausschließlich Richtungswechsel verarbeiten möchte, muss diese zusätzlich in seiner Automatisierung absichern, z. B. durch eine Zustandsprüfung.

#### Langsamere Entwicklungen über MaxCheck erkennen

```text
attr MS_Test MSwitch_Func_TEND temperature->4->0.5->TemperaturTrend->1
```

Der optionale fünfte Parameter 1 aktiviert die zusätzliche Prüfung gegenüber gespeicherten Maximal- bzw. Minimalwerten des neueren Gruppenmittelwerts, sofern der normale Gruppenvergleich noch keine Änderung ausgelöst hat. Bei fallender Richtung kann als Vergleich ein höherer gespeicherter Maximalwert dienen, bei steigender Richtung ein niedrigerer gespeicherter Minimalwert. Dadurch können auch kleinere, sich über mehrere aufeinanderfolgende Messungen aufbauende Veränderungen die Schwelle erreichen. Nach einer erkannten Änderung werden die Vergleichsextreme neu vom aktuellen Gruppenmittelwert aus aufgebaut.

Das Verfahren ist kein Vergleich mit den absoluten Tageshöchst- und -tiefsttemperaturen und keine statistische Trendgerade. Ohne MaxCheck (0 oder weggelassen) werden nur die beiden Gruppenmittelwerte verglichen. Mehrere Definitionen sind durch Komma zu trennen.

Beispielbedingung:

```text
[$SELF:TemperaturTrend_change] eq "changed" AND [$SELF:TemperaturTrend_direction_tendenz] eq "down"
```

Nach dem Neustart oder dem Löschen der History muss die erforderliche Anzahl an Messwerten erneut gesammelt werden. Verwende positive Gruppengrößen und sinnvolle positive Schaltschwellen.

### Historie zurücksetzen und Ergebnisse weiterverwenden

```text
set MS_Test del_history_data
set MS_Test del_function_data
```

del_history_data entfernt den internen Verlauf sowie die zugehörigen History-Readings. Der Löschfilter erfasst Readingnamen mit _h; entsprechende selbst angelegte Readings vorher überprüfen. del_function_data leert den Funktionsverlauf und entfernt die früheren Standardnamen DIFFERENCE, TENDENCY und AVERAGE. Individuell vergebene Ergebnisreadings werden dabei nicht generell gelöscht; sie können daher alte Werte anzeigen, bis wieder eine Berechnung erfolgt. Falls erforderlich, individuelle Ergebnis- bzw. Extremwertreadings gezielt über FHEM löschen.

Berechnete Werte können in Schaltbedingungen, Set-Befehlen, Darstellungen und anderen FHEM-Geräten verwendet werden. Soll ein anderes Gerät auf ein neu berechnetes Reading reagieren, dessen Eventerzeugung beachten.

## 11. Weitere Funktionen zur Ereignisverarbeitung

### Eigene Readings berechnen – MSwitch_Readings

Mit diesem Attribut können eigene Readings unmittelbar im MSwitch berechnet werden. Im Unterschied zu üblichen FHEM-userReadings sind sie auf die Verarbeitungsabläufe von MSwitch abgestimmt und insbesondere zur Weiterverwendung in Bedingungen und Befehlen gedacht.

```text
Temperatur{ReadingsNum("Sensor","temperature",0)},Lichtstatus{ReadingsVal("Lampe","state","undef")}
```

Dieses Beispiel gehört in das Attribut MSwitch_Readings. Es erzeugt Temperatur und Lichtstatus. Syntax: Readingname[:Eventmuster]{Perl-Ausdruck}. Ohne Eventmuster gilt die allgemeine Zuordnung .*. Mehrere Definitionen werden durch Komma getrennt. Der aktuelle Parser verarbeitet bis zu zehn Definitionen pro Durchlauf; einfache Ausdrücke sind vorzuziehen. Bei sehr komplexen Perl-Berechnungen eine eigene FHEM-Hilfsfunktion verwenden.

### Events umwandeln – MSwitch_EventMap

Mit dieser Funktion können eingehende Events auf ein gemeinsames Format gebracht werden. Anders als FHEM-eventMap betrifft sie die MSwitch-interne Verarbeitung eingehender Events, nicht die ausgehenden Befehle des Gerätes.

```text
attr MS_Test MSwitch_EventMap pressed:on:EVTPART3 released:off:EVTPART3
```

Der Wert pressed wird in on und released in off geändert. Die Syntax lautet Suchmuster:Ersatz[:Eventteil]. Über EVTPART1, EVTPART2 oder EVTPART3 kann ein einzelner Teil bearbeitet werden. EVENT wendet das Mapping auf die Eventteile an, EVENTFULL auf den gesamten Eventstring. Mit einem führenden Trennzeichen lassen sich mehrere Mappings auch anders als durch Leerzeichen trennen. Doppelpunkte innerhalb eines Musters oder Ersatzes müssen geschützt werden.

Nach dem Mapping gelten die neuen Namen/Werte für die weitere interne Verarbeitung; EVENT_ORG hält die ursprüngliche Information bereit. Auslöser, Bedingungen und nachgeschaltete Berechnungen daher auf die gemappten Werte abstimmen.

### Eventerzeugung gezielt steuern

MSwitch_generate_Events = 1 erlaubt die reguläre Eventerzeugung der MSwitch-Readings. Mit 0 wird sie in vielen Verarbeitungspfaden unterdrückt. Das reduziert die Anzahl von FHEM-Events, beispielsweise bei häufig aktualisierten Diagnosewerten. state wird in der zentralen Eventprüfung grundsätzlich freigegeben; einzelne Funktionspfade können abweichen.

Mit MSwitch_generate_Events_selected werden bei abgeschalteter allgemeiner Eventerzeugung einzelne Readingnamen freigegeben:

```text
attr MS_Test MSwitch_generate_Events 0
attr MS_Test MSwitch_generate_Events_selected TemperaturMittel,TemperaturTrend_change
```

Damit können andere Automatisierungen auf die gewünschten Ergebnisreadings reagieren. Änderungen der Readingwerte und die Erzeugung eines Events sind unterschiedliche Vorgänge; außerdem können die FHEM-Standardattribute zur Eventfilterung die Ausgabe weiter einschränken.

### Wartezeiten und Entprellung

MSwitch_Wait legt nach einem passenden CMD1-/CMD2-Auslöser eine allgemeine Sperrzeit fest. Das ist zum Beispiel sinnvoll, wenn ein Bewegungsmelder innerhalb eines kurzen Zeitraums sehr viele Events sendet.

```text
attr MS_Test MSwitch_Wait 30
set MS_Test wait 10
```

Das Attribut veranlasst eine Sperrphase nach passenden Auslösern; der einzelne Set-Befehl eine unmittelbare Wartephase. waiting kann den Endzeitpunkt der Sperre anzeigen.

MSwitch_Event_Wait erlaubt getrennte Sperrzeiten:

```text
Taster:state:on->30
Sensor:temperature:.*->10
```

Jede Definition steht in einer eigenen Attributzeile. Die zweite Regel bezieht sich auf passende Werte des angegebenen Readings. Auch die spezielle bedingte Wildcard-Schreibweise Sensor:temperature:.*[*>30]->10 ist vorgesehen. Vor allem bei einer Historie beachten: herausgefilterte bzw. blockierte Events stehen danach möglicherweise nicht mehr für die Funktionswerte zur Verfügung.

### Sequenzen – mehrere Events in bestimmter Reihenfolge

Mit MSwitch_Sequenz und MSwitch_Sequenz_time lassen sich Kombinationen aufeinanderfolgender Ereignisse erkennen. So kann beispielsweise die Folge eines mehrfach betätigten Tasters eine andere Aktion auslösen als ein einzelner Tastendruck.

Aktiviere für die Aufzeichnung zunächst eine ausreichend große MSwitch_Eventhistory. Am einfachsten wird die gewünschte Reihenfolge über das Eventlog aufgezeichnet, anschließend in der Ansicht sequenzformated geprüft und über die Übernahmefunktion gespeichert. Mehrere alternative Sequenzen werden im Attribut durch / getrennt; die vollständigen Events innerhalb einer Folge durch Leerzeichen. Das Zeitfenster wird in Sekunden angegeben.

```text
attr MS_Test MSwitch_Sequenz_time 5
```

Bei erkannter Folge werden SEQUENCE und SEQUENCE_Number aktualisiert. match_sequenz kann als Auslöser dienen. Bedingung für die erste konfigurierte Folge:

```text
[$SELF:SEQUENCE_Number] eq "1"
```

Bei Übernahme einer neuen Sequenz aus dem Eventlog können vorhandene Sequenzattribute überschrieben werden.

## 12. Individuelle Bediengeräte und erweiterte Funktionen

### Eigene Set-Befehle und Eingabeelemente

Im Dummy-Modus kann ein MSwitch ein virtuelles Bediengerät mit eigenen Befehlen darstellen. Beispiel für einen Sollwertgeber:

```text
attr MS_Test setList desired-temp:slider,5,0.5,30 mode:auto,off
attr MS_Test readingList desired-temp mode
```

desired-temp erhält einen Slider mit 5 bis 30 und Schrittweite 0,5; mode eine Auswahl auto/off. Befehle, die in readingList aufgeführt sind, aktualisieren die entsprechenden Readings statt nur den allgemeinen Zustand. Mit webCmd, stateFormat, devStateIcon und anderen üblichen FHEM-Attributen kann das Gerät individuell dargestellt werden.

MSwitch_setList ergänzt dynamische Auswahlmöglichkeiten auf Grundlage von FHEM-DevSpecs, beispielsweise:

```text
attr MS_Test MSwitch_setList auswahl:[TYPE=Dummy]
```

Damit kann eine Geräteauswahl aus den tatsächlich vorhandenen Dummy-Geräten entstehen. Prüfe mit set MS_Test ?, welche Optionen angeboten werden. Im Expertenmodus lassen sich eigene Set-Einträge außerdem zur Laufzeit über Dynsetlist, Dynsetlist_add, Dynsetlist_delete und Dynsetlist_clear verändern.

### Gerätegruppen – MSwitch_Device_Groups

Mehrere Geräte mit gemeinsamen Set-Befehlen lassen sich zu einer Gruppe zusammenfassen:

```text
attr MS_Test MSwitch_Device_Groups Lichtgruppe->Lampe1,Lampe2
```

Das Attribut kann mehrere Gruppen zeilenweise enthalten. Auch DevSpecs sind möglich. MSwitch erzeugt MSGroup_Lichtgruppe und bietet die Gruppe als Aktionsziel an. Gemeinsame Befehle der Mitglieder können auf die gesamte Gruppe angewendet werden. Vor dem Einsatz überprüfen, dass alle Gruppenmitglieder den vorgesehenen Befehl unterstützen.

### Wiederverwendbare Snippets – MSwitch_Snippet

Snippets erlauben, häufiger benötigte Befehle oder Bedingungen zentral zu hinterlegen. Beispielinhalt des mehrzeiligen Attributs:

```text
[Snippet:licht_an]
set Lampe on
[Snippet:fenster_zu]
[Fenster:state] eq "closed"
```

In einem Aktionsfeld wird dann [Snippet:licht_an] und in einem Bedingungsfeld [Snippet:fenster_zu] eingetragen. Ändert sich der zentral gepflegte Inhalt, wirken die Änderungen bei den nächsten Verwendungen. Mehrere Befehle müssen eigene geeignete Trennzeichen enthalten, da die Snippet-Ersetzung Zeilenumbrüche entfernen kann.

### Vorherige Zustände sichern – MSwitch_lastState

Diese Funktion merkt sich Gerätewerte vor einem Befehlszweig, um sie später wiederherzustellen. Ein typischer Anwendungsfall ist eine kurzzeitige Lichtszene oder Benachrichtigung, nach der die ursprüngliche Helligkeit wiederhergestellt werden soll.

```text
attr MS_Test MSwitch_lastState 1:Lampe:state,1:Dimmer:pct
set MS_Test restore_lastStates cmd1
```

Die erste Zahl gibt den Zweig an, vor dessen Ausführung gespeichert wird (1 = CMD1, 2 = CMD2). Danach folgen das Gerät und das Reading. In lastState_Lampe_state und lastState_Dimmer_pct werden die Werte gespeichert. restore_lastStates cmd1 bzw. cmd2 setzt die Werte des betreffenden Zweigs zurück.

Der Standard-Wiederherstellungsbefehl orientiert sich am Readingnamen; state wird als Schaltwert behandelt. Bei anders benannten Gerätebefehlen ist optional eine Zuordnung als viertes Feld möglich, beispielsweise alterWert->Befehl/andererWert->andererBefehl. Die tatsächlichen Set-Befehle am Zielgerät prüfen. Die Sicherung enthält nur die ausdrücklich angegebenen Werte und ist kein vollständiges Gerätebackup. Eine erneute Sicherung kann den vorherigen gespeicherten Wert überschreiben.

### Zufall erzeugen

MSwitch_RandomNumber erlaubt, eine nichtnegative ganze Zufallszahl zu erzeugen. Mit dem Attributwert 10 werden ganzzahlige Werte von 0 bis einschließlich 10 generiert; je nach Verarbeitungskontext stehen RandomNr und RandomNr1 zur Verfügung. Bedingungen können damit beispielsweise mehrere Varianten eines Ablaufs zufällig auswählen.

MSwitch_RandomTime definiert einen Bereich für zufällige Verzögerungen:

```text
attr MS_Test MSwitch_RandomTime 00:00:10-00:01:00
```

Die Untergrenze muss kleiner als die Obergrenze sein. Die vorgesehene Verzögerungsangabe ist [random], das erzeugte Randomtimer-Reading enthält die ermittelte Anzahl Sekunden. Im vorliegenden Code kann die Eingabeprüfung vor der Zufallsauswertung greifen; die tatsächliche Funktion von [random] im verwendeten Verzögerungsfeld deshalb vor produktivem Einsatz überprüfen. RANDOM als Zeittrigger für zufällige Uhrzeiten ist davon unabhängig.

### Doppelte Befehlsfolgen unterdrücken

MSwitch_Switching_once = 1 verhindert, dass derselbe zuletzt ausgeführte Befehlsstapel unverändert noch einmal ausgeführt wird. Bei häufigen Sensorereignissen kann dies überflüssige Gerätebefehle einsparen. Es ist aber kein Abgleich mit dem tatsächlichen Zustand der Zielgeräte. Wird eine Lampe außerhalb des MSwitch manuell umgeschaltet, kann dieselbe Befehlsfolge dennoch unterdrückt bleiben.

```text
set MS_Test reset_Switching_once
```

Dieser Befehl hebt die gespeicherte Sperre auf.

### HTTP-Daten und GET-Antworten auswerten

MSwitch kann Daten von einer HTTP-Schnittstelle abrufen und daraus Readings erstellen. Für eine lokale Geräte-API mit einer Antwort wie {"temperature":22.5} eignet sich folgende Extraktionsregel:

```text
attr MS_Test MSwitch_ExtraktfromHTTP Temperatur->"temperature":([0-9.]+)
set MS_Test loadHTTP http://sensor.local/status
get MS_Test HTTPresponse
```

Die Beispieladresse muss durch eine vorhandene Schnittstelle ersetzt werden. Das Suchmuster ist ein regulärer Ausdruck; der Inhalt in der runden Klammer ist der zu extrahierende Wert. Pro Attributzeile kann eine Regel angegeben werden. Bei mehreren Treffern enthält das Ergebnisreading eine kommagetrennte Liste; zusätzlich können Readings mit _0, _1 usw. entstehen. Ohne Treffer wird no match gespeichert.

MSwitch_ExtraktHTTPMapping führt anschließende Suchmuster-Ersetzungen durch. Beispielsweise:

```text
true->on
false->off
```

MSwitch_ExtraktHTTP_max legt die Obergrenze der zusätzlichen nummerierten Treffer fest (standardmäßig 1000, im Code inklusive Indexgrenze). Die vollständige zuletzt gespeicherte Antwort kann über HTTPresponse betrachtet werden. Auch unterstützte GET-Antworten können entsprechend ausgewertet werden. Der HTTP-Aufruf verwendet einen blockierenden Abruf; bei nicht erreichbaren Servern oder sehr großen Antworten kann dies FHEM belasten. Abrufe daher maßvoll planen und sensible Zugangsdaten nicht unnötig in Readings oder Protokollen ablegen.

### Systemerweiterungen und eigene Ansichten

MSwitch_SysExtension ermöglicht die Einbindung eigener Bedien- und Anzeigeinhalte auf Basis von HTML/JavaScript und verfügbaren MSwitch-Widgets. Option 0 deaktiviert die Erweiterung, 1 zeigt sie in der Detailansicht, 2 zusätzlich in der Raumansicht. Damit sind beispielsweise eigene Heizungsanzeigen, Gerätestatus-Übersichten oder speziell angepasste Bedienfelder möglich.

Voraussetzung ist eine passende Systemerweiterungs-Konfiguration. Die verfügbaren Widgets hängen von den installierten Zusatzdateien ab. Fertige Vorlagen können verwendet werden, soweit sie vorhanden sind. Unbekannten bzw. nicht vertrauenswürdigen HTML- und JavaScript-Code nicht in die FHEM-Oberfläche einfügen.

## 13. Zähler und Statusinformationen

### Ein- und Ausschaltzeiten erfassen

MSwitch_State_Counter aktiviert die Erfassung des eigenen on-/off-Zustands (außer Notify):

| Wert | Funktion |
|---|---|
| off | Keine Zählung. |
| 24_Hours | Zählung mit täglichem Zurücksetzen um Mitternacht. |
| manuell | Die Aufzeichnung läuft, bis sie manuell zurückgesetzt wird. |
| after_switch | Rückstellung nach dem Schaltvorgang, sodass die vorherige Zustandsdauer im zugehörigen Zweig verwendet werden kann. |

on_count und off_count zählen Schaltvorgänge bzw. entsprechende Aufrufe. on_time und off_time geben die erfassten Zustandsdauern in Sekunden an. last_ON_OFF_switch hält den Zeitstempel des letzten gezählten Wechsels.

```text
set MS_Test reset_status_counter
```

Das sind die Zustände des MSwitch, nicht zwingend eine unabhängig gemessene Betriebszeit des Zielgerätes.

### Ereigniszähler CMD1 und CMD2

Die Attribute MSwitch_Reset_EVT_CMD1_COUNT und MSwitch_Reset_EVT_CMD2_COUNT aktivieren die zugehörigen Readings EVT_CMD1_COUNT bzw. EVT_CMD2_COUNT. Beim Setzen des Attributs wird der Zähler zurückgesetzt. Wert 0 steht für eine nicht begrenzte Zählung; ein positiver Wert legt einen Höchstwert fest, nach dessen Erreichen der Zähler im folgenden Verarbeitungsdurchlauf zurückgesetzt werden soll. Im aktuellen Entwicklungsstand verwendet die Rücksetzprüfung des CMD2-Zählers allerdings den Grenzwert von CMD1; für unterschiedliche Grenzwerte ist das Verhalten deshalb vor dem Einsatz zu überprüfen.

Beispiel: Ein bestimmter Eventzweig soll nach drei passenden Auslösungen eine weitere Aktion erlauben.

```text
attr MS_Test MSwitch_Reset_EVT_CMD1_COUNT 3
```

Bedingung in einer Aktion:

```text
[$SELF:EVT_CMD1_COUNT] >= 3
```

Die Zähler beziehen sich auf erkannte Eventtrigger und nicht zwingend auf erfolgreich ausgeführte Zielgerätebefehle. Durch set MS_Test reset_cmd_count 1 beziehungsweise 2 oder all lassen sie sich zurücksetzen.

## 14. Attribute – vollständige Übersicht

Die folgenden Tabellen enthalten die in den normalen und den beiden Dummy-Attributlisten des untersuchten Modulstands verfügbaren MSwitch-Attribute sowie die dort ausdrücklich aufgeführten FHEM-Standardattribute. Viele Attribute werden erst in bestimmten Betriebsarten angezeigt. Zum Ändern entweder die FHEM-Attributauswahl benutzen oder die Kommandozeile:

```text
attr MS_Test MSwitch_Expert 1
deleteattr MS_Test MSwitch_Expert
```

Bei mehrzeiligen Inhalten empfiehlt sich der Attributeditor in FHEMWEB. Werte in den Tabellen bezeichnen die vorgesehenen Optionen, nicht grundsätzlich die bei jeder Installation gesetzte Vorgabe.

### Betriebsart und Ausführung

| Attribut | Optionen / Funktion |
|---|---|
| MSwitch_Mode | Full, Notify, Toggle, Dummy: Betriebsart. |
| MSwitch_Expert | 0/1: Erweiterte Konfigurationsfelder anzeigen. |
| MSwitch_Modul_Mode | 0/1: Reduzierte Bedienoberfläche für vorkonfigurierte, modulartige Geräte; keine Zugriffssperre. |
| MSwitch_Selftrigger_always | 0 passiver Dummy, 1 aktiver Dummy. 2 wird angeboten, ist aber nicht durchgängig als eigene Betriebsart definiert. |
| disable | 0/1: Deaktivieren; beim Setzen auf 1 werden anstehende Delays und Zeittrigger gelöscht. |
| disabledForIntervals | FHEM-Zeitintervalle für zeitabhängige Deaktivierung. |
| MSwitch_Safemode | 0 aus, 1 automatische Deaktivierung, 2 zeitweilige Blockade bei Schleifenverdacht. |
| MSwitch_Startdelay | 0, 10, 20, 30, 60, 90, 120 Sekunden Wartezeit für Notify-Verarbeitung nach FHEM-Start. |
| MSwitch_Wait | Allgemeine Sperrzeit nach passenden Auslösern, in Sekunden bzw. unterstützter Readingangabe. |
| MSwitch_Event_Wait | Individuelle Ereignissperren im Format Event->Sekunden, je eine Regel pro Zeile. |
| MSwitch_Switching_once | 0/1: Identische zuletzt ausgeführte Befehlsfolgen unterdrücken. |
| MSwitch_CMD_processing | block/line: Freie FHEM-Befehle als gemeinsamer Block oder zeilen-/befehlsweise (Semikolon-Aufteilung) behandeln. |
| MSwitch_Condition_Time | 0/1: Globale Auslösebedingung auch auf Zeittrigger anwenden. |
| MSwitch_INIT | save/cfg: Initialisierung aus fhem.save bzw. fhem.cfg/Definition. Bestehende Konfiguration nicht ohne Grund umstellen. |

### Timer, Verzögerungen und Zähler

| Attribut | Optionen / Funktion |
|---|---|
| MSwitch_Delete_Delays | 0–4: Strategie zum automatischen Löschen vorhandener Delays; 4 ohne eindeutig belegte zusätzliche Wirkung. |
| MSwitch_Delay_Count | 0, 1, 5, 10, 30, 60: Aktualisierungsintervall des Delay-Countdowns in Sekunden; 0 deaktiviert reguläre Updates. |
| MSwitch_Format_Lastdelay | Countdown-Format, z. B. HH:MM:SS; auch ss für Sekunden. |
| MSwitch_RandomTime | HH:MM:SS-HH:MM:SS: Bereich für eine zufällige Dauer. Aktuelle Verzögerungsauswertung prüfen. |
| MSwitch_RandomNumber | Nichtnegative Ganzzahl: Obergrenze für RandomNr bzw. RandomNr1. |
| MSwitch_State_Counter | off/24_Hours/manuell/after_switch: Zustandszeiten und Schaltzählung. |
| MSwitch_Reset_EVT_CMD1_COUNT | Rücksetzgrenze des Eventzählers für CMD1; 0 unbegrenzt. Setzen stellt Zähler auf 0. |
| MSwitch_Reset_EVT_CMD2_COUNT | Rücksetzgrenze für CMD2; im aktuellen Stand abweichende Rücksetzprüfung beachten (Kapitel 13). |

### Events, History und Logik

| Attribut | Optionen / Funktion |
|---|---|
| MSwitch_generate_Events | 0/1: Reguläre Eventerzeugung für MSwitch-Readings unterdrücken/erlauben. |
| MSwitch_generate_Events_selected | Kommagetrennte Readingnamen: Einzelne Reading-Events gezielt freigeben. |
| MSwitch_EventMap | Muster:Ersatz[:Eventteil]: Eingehende Events umwandeln. |
| MSwitch_Eventhistory | 0, 1, 2, 3, 4, 5, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 150, 200: Verlaufsgröße; 0 keine gespeicherten Werte. |
| MSwitch_Eventhistory_to_Reading | 0/1: Verlaufswerte als _h0, _h1 usw. ausgeben. |
| MSwitch_Eventhistory_timestamp_to_Reading | 0/1: Zusätzliche Unix-Zeitstempel der History-Readings. |
| MSwitch_Eventhistory_realtime_to_Reading | 0/1: Zusätzliche lesbare Datum-/Uhrzeitwerte. |
| MSwitch_Sequenz | Ereignisfolge(n); Alternativen durch / getrennt. |
| MSwitch_Sequenz_time | Zeitfenster für die Sequenz in Sekunden (Fallback 5). |
| MSwitch_Func_AVG | Reading->Anzahl->Zielreading: Gleitender Durchschnitt. |
| MSwitch_Func_DIFF | Reading->Historienindex->Zielreading: Differenz. |
| MSwitch_Func_TEND | Reading->Gruppengröße->Schwelle->Präfix[->MaxCheck]: Tendenz. |
| MSwitch_Readings | Reading[:Eventmuster]{Perl-Ausdruck}: Eigene berechnete Readings. |
| MSwitch_Snippet | [Snippet:Name] mit nachfolgenden Inhaltszeilen: Wiederverwendbare Befehle und Bedingungen. |
| MSwitch_lastState | Zweig:Gerät:Reading[:Mapping]: Vorherige Gerätewerte sichern. |

### Geräte, Befehle und externe Daten

| Attribut | Optionen / Funktion |
|---|---|
| setList | Individuelle FHEM-Set-Befehle samt Widgets. |
| readingList | Leerzeichengetrennte Readingnamen für eigene Set-Befehle. |
| MSwitch_setList | DevSpec- und Reading-basierte dynamische Setlisten. |
| useSetExtensions | 0/1: FHEM-SetExtensions im Dummy-Modus verwenden, soweit unterstützt. |
| MSwitch_Device_Groups | Name->Geräteliste: Geräte gruppieren. Mehrere Regeln zeilenweise. |
| MSwitch_Include_Devicecmds | 0/1: Reguläre Gerätebefehle in die Aktionsauswahl aufnehmen. |
| MSwitch_Include_Webcmds | 0/1: Befehle aus webCmd der Zielgeräte aufnehmen. |
| MSwitch_Include_MSwitchcmds | 0/1: Individuelle Befehle aus MSwitchcmd in die Aktionsauswahl übernehmen. |
| MSwitch_Activate_MSwitchcmds | 0/1: Zusätzliches globales Geräteattribut MSwitchcmd zur individuellen Befehlsauswahl registrieren. |
| MSwitch_Ignore_Types | Leerzeichengetrennte Typen, die nicht angeboten werden sollen; auch spezielle DevSpec-Filter sind vorgesehen. |
| MSwitch_Extensions | 0/1: Erweiterte Befehlsoption MSwitchtoggle anbieten. |
| MSwitch_DeleteCMDs | manually (Befehlsliste gespeichert, manuell aktualisieren), automatic (zeitweise speichern), nosave (bei jedem Aufruf neu ermitteln). Betrifft den Gerätebefehlscache. |
| MSwitch_ExtraktfromHTTP | Reading->RegEx: Werte aus HTTP-/GET-Antwort extrahieren. |
| MSwitch_ExtraktHTTPMapping | Suchmuster->Ersatz: Extrahierte Werte umwandeln. |
| MSwitch_ExtraktHTTP_max | Grenze für nummerierte HTTP-Trefferreadings. |
| MSwitch_SysExtension | 0 aus, 1 Detailansicht, 2 auch Raumansicht: Eigene HTML-/Widget-Anzeige. |

### Oberfläche und Diagnose

| Attribut | Optionen / Funktion |
|---|---|
| MSwitch_Language | Sprachcode, z. B. DE/EN/RU; abhängig von installierten Sprachdateien. |
| MSwitch_use_WebWidgets | 0/1: FHEMWEB-Widgets in den Einstellungen der Aktionsbefehle nutzen. |
| MSwitch_Comments | 0/1: Kommentarfelder anzeigen. |
| MSwitch_Comment_to_Room | 0/1: Kommentar auch in der Raumansicht anzeigen. |
| MSwitch_Hidecmds | Kommagetrennte Prioritäten von in der Detailansicht zu verbergenden Aktionen; keine Deaktivierung. |
| MSwitch_Help | 0/1: Integrierte kontextsensitive Hilfe anzeigen. |
| MSwitch_Debug | 0 aus, 1 Prüfoptionen, 2 erweiterte Protokollierung mit unterdrückter Ausführung in zentralen Pfaden, 3 Protokollierung mit Ausführung. Wert 4 ist teilweise im aktiven Dummy vorhanden, ohne festgelegte allgemeine Anwenderfunktion. |
| MSwitch_Read_Log | 0/1: FHEM-Logmeldungen für die Verarbeitung im MSwitch berücksichtigen. |
| MSwitch_Statistic | 0/1: Laufzeitstatistiken zur Analyse der Ereignis- und Verarbeitungslast. |
| stateFormat | Übliches FHEM-Attribut für Anzeigeformat des Zustandes; keine Änderung der Automatisierungslogik. |

Weitere FHEM-Standardattribute, beispielsweise event-on-change-reading, event-on-update-reading, alias, room und devStateIcon, können nach den üblichen FHEM-Regeln eingesetzt werden.

Historische Hilfetexte erwähnen auch MSwitch_Lock_Quickedit, MSwitch_Event_Id_Distributor und MSwitch_Trigger_Filter. Diese stehen nicht als reguläre Attribute in der aktuellen Attributliste. Für die Gerätauswahl, den Event-Verteiler und die Triggereingrenzung vorzugsweise die aktuellen Oberflächenfunktionen verwenden.

## 15. Befehle über die FHEM-Kommandozeile

Die angebotene Auswahl hängt von Betriebsart, Expertenmodus, aktivierten Funktionen und optionalen Zusatzdateien ab:

```text
set MS_Test ?
get MS_Test ?
```

Einige Funktionen sind zusätzlich über Schaltflächen im Gerät erreichbar. Die nachfolgenden Listen beschreiben die Anwenderbefehle; nicht dazu gedacht sind die internen, kodierten Speicher- und Kommunikationsbefehle der Weboberfläche.

### Schalten und steuern

| Set-Befehl nach set MS_Test | Funktion |
|---|---|
| on / off | Eigenen Zustand schalten, zugehörigen Befehlszweig ausführen (passender Modus). |
| toggle | Eigenen Zustand umschalten (soweit angeboten). |
| active / inactive | Automatik aktivieren/deaktivieren, Zeittrigger neu planen/entfernen. Kein universeller Sicherheits-Aus-Schalter für alle direkten Befehle. |
| exec_cmd_1 / exec_cmd_2 | CMD1 bzw. CMD2 direkt ausführen, ohne gewöhnlichen externen Trigger. Die direkte Ausführung kann die normale Bedingungsprüfung umgehen. |
| exec_cmd_1 ID 2 / exec_cmd_2 ID 2 | Gezielte Ausführung der entsprechenden ID. Ein zusätzlicher Wert kann als ARG übergeben werden. |
| timer on / timer off | Zeittrigger ein-/ausschalten. |
| reload_timer | Zeittrigger neu berechnen. |
| del_delays | Anstehende Verzögerungen entfernen; je nach Option gezielte Löschung. |
| del_repeats | Anstehende Befehlswiederholungen entfernen. |
| wait 30 | Wartephase von 30 Sekunden setzen. |
| fakeevent | Ein Event zur Prüfung simulieren; die damit verbundenen Aktionen können tatsächlich ausgeführt werden. |
| restore_lastStates cmd1 oder cmd2 | Vorher gespeicherte Gerätewerte wiederherstellen. |
| reset_Switching_once | Sperre identischer Befehlsfolge aufheben. |
| reset_status_counter | Eigene Zustandszähler/-zeiten zurücksetzen. |
| reset_cmd_count 1/2/all | CMD-Eventzähler zurücksetzen. |
| del_history_data | Verlauf und History-Readings löschen. |
| del_function_data | Funktionsverlauf und frühere Standard-Ergebnisreadings löschen. |
| loadHTTP URL | HTTP-Antwort abrufen und auswerten. |
| Dynsetlist / Dynsetlist_add / Dynsetlist_delete / Dynsetlist_clear | Dynamische Setliste festlegen, ergänzen, reduzieren oder leeren (Expertenmodus). |

### Verwaltung und Diagnose

| Befehl nach set MS_Test | Funktion |
|---|---|
| backup_MSwitch | Einzelbackup erstellen. |
| fullbackup | Gesamtbackup der MSwitch-Geräte, soweit der Befehl verfügbar ist. |
| wizard | Assistent für Vorlagen bzw. Import vorhandener at-/notify-Definitionen; bei neuem Gerät und verfügbarer Zusatzdatei. |
| reset_device | Vollständiges Zurücksetzen über die bestätigte Reset-Funktion; Konfiguration und Werte gehen verloren. |
| change_renamed | Umbenannte bzw. nicht mehr vorhandene Geräte über die Namenskorrektur ersetzen. |
| reload_Assoziations | Gerätebezüge neu ermitteln (Schreibweise des Modulbefehls beibehalten). |
| writelog LOGLEVEL TEXT | Eintrag im FHEM-Log erzeugen. |
| clearlog | Gespeichertes Debugprotokoll löschen, wenn verfügbar. |

### Get-Befehle

| Befehl nach get MS_Test | Funktion |
|---|---|
| active_timer show | Anstehende Zeittrigger und Verzögerungen anzeigen. |
| active_timer delete | Änderungen durchführen: Delays löschen und Timer neu berechnen; nicht nur anzeigen. |
| Eventlog timeline | Zeitlicher Verlauf von Events und Auswahl von Einträgen. |
| Eventlog sequenzformated | Eventfolge für Sequenzkonfiguration aufbereiten. |
| Eventlog clear | Aufgezeichnete Events löschen. |
| HTTPresponse | Zuletzt gespeicherte HTTP-/GET-Antwort anzeigen. |
| statistics | Laufzeitstatistik bei aktiviertem MSwitch_Statistic anzeigen. |
| config | Informationen zur Konfiguration bzw. Konfigurationsdarstellung. |
| support_info | Diagnoseinformationen für die Fehlersuche zusammenstellen. |
| restore_MSwitch_Data | Vorhandenes Einzelbackup wiederherstellen. Trotz get-Syntax eine schreibende Aktion! |
| sysextension | Systemerweiterung bei entsprechender Aktivierung öffnen. |

Befehlstests, Eventtests und Condition-Prüfungen in der Oberfläche sind zur Fehlersuche gedacht, aber nicht pauschal nebenwirkungsfrei. Vor allem ein Befehlstest oder Fakeevent kann ein physisches Gerät schalten.

## 16. Die wichtigsten Readings

Neben den selbst angelegten Readings stellt das Modul abhängig von seinen Einstellungen zahlreiche Informationen bereit. Nicht benötigte Readings müssen nicht existieren.

| Reading | Bedeutung |
|---|---|
| state | Eigener Status, z. B. on/off, active/inactive oder ein Dummy-Wert. |
| EVENT / EVTFULL | Letztes verarbeitetes Event bzw. vollständiger Eventstring. |
| EVTPART1 / EVTPART2 / EVTPART3 | Einzelteile des verarbeiteten Events. |
| EVENT_ORG | Ursprüngliches Event bei aktiviertem EventMap. |
| EVENTCONF | Eventmonitor-Konfiguration bzw. Informationen zur Eventerfassung. |
| Parameter | Übergebener Parameter bei bestimmten Schaltaufrufen. |
| timer | Aktivierung der Zeittrigger. |
| Next_Timer / Next_Timer_ARG | Nächster berechneter Zeittrigger und zugehöriges Argument. |
| last_cmd / last_exec_cmd | Zuletzt bearbeiteter Zweig bzw. Befehlsfolge (ggf. gekürzt). |
| last_ID | Zuletzt bearbeitete ID. |
| last_device_trigger | Zuletzt erfasste Auslöseart. |
| last_toggle_state | Von MSwitchtoggle ermittelter bzw. gespeicherter Befehl. |
| waiting | Ende der aktuellen Wartephase als Zeitwert. |
| Safemode | Hinweis auf ausgelösten Schleifenschutz. |
| RandomNr / RandomNr1 / Randomtimer | Erzeugte Zufallswerte. |
| EVT_CMD1_COUNT / EVT_CMD2_COUNT | Ereigniszähler bei Aktivierung. |
| on_count / off_count | Anzahl entsprechender eigener Schaltaufrufe. |
| on_time / off_time | Erfasste Zustandszeiten in Sekunden. |
| last_ON_OFF_switch | Zeitstempel des zuletzt gezählten Schaltvorgangs. |
| SEQUENCE / SEQUENCE_Number | Erkannte Ereignissequenz bzw. deren Nummer. |
| Dynsetlist | Dynamische Setliste. |
| lastsetting_delay_cmd | Zweig der zuletzt eingerichteten Verzögerung. |
| lastsetting_delay_ident | Ident-Name der Verzögerung. |
| lastsetting_delay_time | Zeit-/Längenangabe der zuletzt eingerichteten Verzögerung. |
| MSGroup_Name | Hinterlegte Gerätegruppe. |
| lastState_Gerät_Reading | Vorher gesicherter Gerätewert. |
| lastState_cmd1_time / lastState_cmd2_time | Zeitpunkt der letzten Sicherung pro Zweig. |
| FullHTTPResponse / FullGETResponse | Vorschau der Antwort oder entsprechende Rückmeldung. |
| Reading_h0, Reading_h1, ... | Verlaufsdaten mit optionalen Zeitreadings. |
| Eigene Readingnamen | Ergebnisse der Funktionsattribute, MSwitch_Readings, HTTP-Extraktion oder eigenen Set-Befehlen. |

Readings mit einem führenden Punkt sowie bestimmte automatisch erzeugte Sicherungsreadings verwaltet das Modul selbst. Sie gehören zur Konfiguration und sollten nicht manuell verändert oder gelöscht werden.

## 17. Fehlersuche, Sicherheit und Systemlast

### Den Schleifenschutz verwenden

Automatisierungen können sich gegenseitig auslösen: Ein MSwitch schaltet ein Gerät, dessen Event wiederum den MSwitch triggert. Bei ungewollter Wiederholung entsteht eine Endlosschleife.

MSwitch_Safemode überwacht deshalb die Auslösungshäufigkeit. Der vorliegende Modulstand verwendet einen Richtwert von mehr als 60 Zugriffen innerhalb von 3 Sekunden.

| Wert | Verhalten |
|---|---|
| 0 | Schleifenschutz aus. |
| 1 | Bemerkte Schleife beendet die Verarbeitung durch Deaktivieren des Gerätes. |
| 2 | Gerät wird vorübergehend blockiert (60 Sekunden). |

Bei einer Safemode-Meldung zuerst die Ursache beheben. Insbesondere eigene Events, globale Trigger, Eventmapping und gegenseitige Schaltabhängigkeiten kontrollieren. Erst danach disable auf 0 setzen oder das Attribut löschen.

Safemode ist ein softwareseitiger Schutz, kein technisches Sicherheitsrelais. Set-Befehle aus dem Webinterface und physische Geräte können unabhängig von der normalen Triggerverarbeitung wirken.

### Debug-Modi

| Wert MSwitch_Debug | Verwendungszweck |
|---|---|
| 0 | Normalbetrieb ohne erweiterte Diagnose. |
| 1 | Zusätzliche Prüfoptionen für Bedingungen und Ereignisse; Diagnoseansicht verfügbar. |
| 2 | Detaillierte Protokollierung, reale Befehlsausführung in wichtigen Ausführungspfaden unterdrückt. |
| 3 | Detaillierte Protokollierung bei normaler Befehlsausführung. |

Debug 2 ist keine vollständig sichere Simulation: Direkt ausgeführte Tests, freie Perl-Ausdrücke oder andere Seiteneffekte können weiterhin wirksam sein. Ausschließlich virtuelle Testgeräte verwenden, wenn keinesfalls eine reale Aktion stattfinden darf. Debug 2 und 3 erhöhen die Systemlast und sollten nach der Fehlersuche zurückgestellt werden.

Das Diagnosefenster bietet – abhängig vom Debug-Modus – die Protokollanzeige, Autoscroll sowie Optionen zum Löschen der sichtbaren Anzeige oder des persistenten Logs.

### Wenn eine Aktion nicht ausgeführt wird

1. Ist der MSwitch aktiviert? Prüfe state, disable und Safemode.
2. Besteht eine Start- oder Wartezeit, oder ist die Zeitsteuerung ausgeschaltet?
3. Erzeugt das Quellgerät überhaupt das erwartete Event? Prüfe FHEM-Eventmonitor und MSwitch-Eventmonitor.
4. Sind Trigger, globaler Filter und eventuell das EventMapping richtig eingestellt?
5. Prüfe die globale und die individuelle Schaltbedingung mit den tatsächlichen Werten.
6. Sind CMD-Zweig, Zielgerät, ID und Priorität richtig zugeordnet? Ist die Aktion nur in der Oberfläche ausgeblendet?
7. Wurde ein verzögerter Befehl eingeplant oder gelöscht? Prüfe active_timer show.
8. Wird die Befehlsfolge möglicherweise durch MSwitch_Switching_once unterdrückt?
9. Bei Berechnungen: Ist die Eventhistorie ausreichend gefüllt und ein regulärer Trigger für das Reading eingerichtet?
10. Aktiviere bei Bedarf Debug 1 oder 3 und untersuche die Meldungen. Teste neue Änderungen zunächst mit einem virtuellen Gerät.

### Systemlast reduzieren

Nutze gezielte Trigger und die Whitelist statt unbeschränkter globaler Überwachung. Begrenze die Eventerzeugung und Eventhistorie auf tatsächlich benötigte Werte. Schalte das automatische Sammeln aller Events nach der Einrichtung wieder aus. Bei vielen Geräten kann eine gespeicherte Gerätebefehlsliste über MSwitch_DeleteCMDs den Seitenaufbau beschleunigen. Aktualisiere sie nach Änderungen an den Zielgeräten.

MSwitch_Statistic = 1 sammelt Statistikdaten, mit denen sich häufige bzw. ungenutzte Ereignisse identifizieren lassen. Anzeige über get MS_Test statistics. Diese Funktion selbst benötigt Rechenzeit und Speicher; nach der Analyse kann sie deaktiviert werden. Die Daten sind nicht dauerhaft über einen Neustart hinweg verfügbar.

MSwitch_Read_Log ermöglicht es, Logmeldungen selbst als Auslöser zu verarbeiten. Diese Funktion sparsam verwenden, weil ein neuer Logeintrag seinerseits weitere Aktionen und Logeinträge auslösen kann.

## 18. Sicherung, Wiederherstellung und Vorlagen

Ein einzelnes MSwitch-Gerät kann über backup_MSwitch gesichert und über die vorgesehene Restore-Funktion wiederhergestellt werden. Für mehrere Geräte steht je nach Oberfläche bzw. Konfiguration ein Gesamtbackup zur Verfügung. Vor umfangreichen Änderungen oder einem Moduswechsel empfiehlt sich zusätzlich eine externe Sicherung von FHEM.

Die Weboberfläche bietet je nach aktivierter Systemkonfiguration weitere Möglichkeiten:

- Raw-Definition: Darstellung der Gerätekonfiguration zum Sichern, Kopieren bzw. Importieren.
- HEX-Definition: Kompakt kodierte Konfiguration für einen entsprechend vorbereiteten define/defmod-Befehl. HEX nicht manuell bearbeiten und nicht als Verschlüsselung betrachten.
- Konfigurationsdevice: Optionale zentrale MSwitch-Einstellungen, Vorlagen und Vorgaben. Installation bzw. Öffnen über die vorgesehene Oberfläche, falls die Zusatzdateien verfügbar sind.
- Undo und Experiment-Sicherung: Änderungen rückgängig machen bzw. einen vorherigen Stand wiederherstellen, sofern aktiviert. Nicht als einziges Backup verwenden; die Undo-Wiederherstellung ist in diesem Entwicklungsstand praktisch zu prüfen.
- Wizard: Vorhandene Vorlagen für häufige Anwendungsfälle. Deren Umfang ist abhängig von den installierten Dateien.
- Reset: Löscht bzw. setzt die Gerätekonfiguration einschließlich Attributen und Readings zurück. Nur nach einer Sicherung und bewusster Bestätigung verwenden.
- Namenskorrektur: Bei umbenannten Ziel- oder Triggergeräten die angebotene Korrektur nutzen und die Beziehungen erneut prüfen.
- Versionsupdate: Bei einem Datenstrukturkonflikt die vorgesehene Aktualisierung durchführen, bevor das Gerät weiter verwendet wird.

Vor dem Import einer fremden HEX-/Raw-Definition prüfen, welche Geräte, Befehle und Perl-Ausdrücke darin verwendet werden. Vor dem Teilen einer Support- oder Raw-Ausgabe private Gerätenamen, Netzwerkadressen und Zugangsdaten kontrollieren. Nach einer Wiederherstellung die Auslöser, Timer, Gerätezuordnungen und gespeicherten Zustände erneut testen.

## 19. Hinweise zum dokumentierten Entwicklungsstand

Das Handbuch wurde für die Beta 8.0.4 in Teilen aktualisiert. Einzelne Beschreibungen stammen noch aus Version 7.73.

Insbesondere die AVG-Anlaufphase, die TEND-Schwellwertlogik, Funktionshistorie bei GLOBAL, die CMD2-Zählerrückstellung, die Zusatzwerte einzelner Attribute, die Zufallsverzögerung und das Undo-Verhalten sind in diesem Handbuch entsprechend eingeordnet. Es handelt sich um eine statische Prüfung, nicht um einen Funktionstest in einer laufenden FHEM-Installation. Von externen Zusatzdateien abhängige Vorlagen, Widgets und Systemerweiterungen können je nach Installation unterschiedlich ausfallen.

Dieses Dokument ist eine eigenständige Anwenderanleitung. Die vorhandene MSwitch-Hilfedatei und alle Programmdateien bleiben unverändert.
