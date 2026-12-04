# Aufgeräumte Oberfläche (`OBF-01`)

Stand: von der Projektleitung am 04.12.2026 freigegeben.

**Wer und warum.** Wer Diktat täglich nutzt, klickt aufs Symbol in der Menüleiste und bekommt ein hohes Fenster mit Hinweisen, Modell, Mikrofon, Stil, drei Modi, letztem Text und vier Seiten Einstellungen. Fast alles davon steht auch im Hauptfenster. Die Menüleiste soll ein kurzes Menü zeigen, das Hauptfenster eine Startseite mit dem Wichtigsten in einer Kopfzeile. Wer das heutige Fenster behalten will, stellt es in den Einstellungen ein.

**Rollen.** Diktat hat einen Nutzer pro Mac-Benutzerkonto, keine Rollen.

## Kriterien

«Kompakt» und «Erweitert» meinen die Ansicht der Menüleiste aus AK01.

| ID | Ausgangslage | Handlung | Erwartetes Ergebnis |
|---|---|---|---|
| OBF-01-AK01 | Einrichtung abgeschlossen | Einstellungen > Allgemein öffnen | Abschnitt «Menüleiste» mit der Auswahl «Ansicht»: «Kompakt» und «Erweitert». Darunter steht: «Kompakt zeigt ein kurzes Menü, alles Weitere steht im Fenster. Erweitert zeigt Modell, Stil, Modi und Einstellungen direkt in der Menüleiste, wie bisher.» Gewählt ist «Kompakt», bei einer neuen Installation und nach dem Update. |
| OBF-01-AK02 | Kompakt, nichts läuft, nichts fehlt | Aufs Symbol in der Menüleiste klicken | Ein Menü mit genau diesen Zeilen in dieser Reihenfolge: Statuszeile «Bereit. fn halten und sprechen» (nicht wählbar, mit dem eingestellten Kürzel und «halten» oder «drücken»), Trennlinie, «Diktat starten», «Diktat öffnen» (⌘O), «Meeting starten …», «Audiodatei umwandeln …», «Letzten Text kopieren», Trennlinie, «Mikrofon», «Glättung», Trennlinie, «Einstellungen …» (⌘,), «Nach Updates suchen …», Trennlinie, «Diktat beenden» (⌘Q), «Version» mit Nummer (nicht wählbar). |
| OBF-01-AK03 | Erweitert | Aufs Symbol klicken | Das heutige Fenster erscheint, mit allen Seiten und Texten unverändert. |
| OBF-01-AK04 | Kompakt oder Erweitert | Die Ansicht umstellen, dann aufs Symbol klicken | Die neue Ansicht gilt ab dem nächsten Klick, ohne Neustart. Keine andere Einstellung ändert sich. |
| OBF-01-AK05 | Kompakt | «Mikrofon» öffnen und eines wählen | Die Zeile zeigt rechts den Namen des aktiven Mikrofons. Das Untermenü zeigt «Systemstandard» und die angeschlossenen Mikrofone, das gewählte mit Haken. Die Wahl gilt sofort und ist dieselbe wie in den Einstellungen. |
| OBF-01-AK06 | Kompakt | «Glättung» öffnen und eine Stufe wählen | Die Zeile zeigt rechts die Stufe. Das Untermenü zeigt «Leicht», «Mittel», «Stark», «KI-Schreibstil», die gewählte mit Haken. Die Wahl gilt ab dem nächsten Diktat und ist dieselbe wie unter Einstellungen > Stil. |
| OBF-01-AK07 | Kompakt, eine App mit Textfeld ist vorne | «Diktat starten» wählen, sprechen, Menü öffnen, «Aufnahme stoppen» wählen | Die Aufnahme startet, das Menü schliesst sich. Während der Aufnahme heisst die Statuszeile «Aufnahme läuft» und die Zeile «Aufnahme stoppen». Der Text landet in der App, die vorne war. |
| OBF-01-AK08 | Kompakt | «Diktat öffnen», «Meeting starten …», «Einstellungen …» wählen | Das Hauptfenster öffnet sich auf «Start», «Meetings», «Einstellungen». «Meeting starten …» nimmt von selbst nichts auf. Läuft schon ein Meeting, heisst die Zeile «Meeting öffnen». |
| OBF-01-AK09 | Kompakt | «Audiodatei umwandeln …» wählen und eine Datei aussuchen | Die Dateiauswahl ist die heutige. Fortschritt und Ergebnis erscheinen im Hauptfenster unter «Audiodatei». |
| OBF-01-AK10 | Kompakt, der Verlauf hat einen Eintrag | «Letzten Text kopieren» wählen | Der jüngste Text liegt in der Zwischenablage. Ohne Eintrag oder bei ausgeschaltetem Verlauf ist die Zeile ausgegraut. |
| OBF-01-AK11 | Kompakt, etwas braucht Aufmerksamkeit: Einfügen nicht freigegeben, Mikrofon fehlt, ist sehr leise oder das MacBook zugeklappt, Modell fehlt, Diktat fehlgeschlagen, Meeting läuft | Menü öffnen, dann «Diktat öffnen» | Die Statuszeile zeigt statt «Bereit …» die wichtigste Meldung in einer Zeile. Der ganze Hinweis mit Text und Schaltfläche von heute steht oben auf «Start». |
| OBF-01-AK12 | Verbotsfall: Kompakt, der Verlauf hat Einträge | Menü öffnen | Das Menü zeigt keinen diktierten Text, auch nicht gekürzt. Wer den Bildschirm teilt und aufs Symbol klickt, zeigt nichts vom Inhalt. |
| OBF-01-AK13 | Hauptfenster | Öffnen | Seitenleiste oben: «Start» (gewählt), «Modi», «Meetings», «Audiodatei». Unten: «Einstellungen», «Neu in Diktat», der Datenschutzhinweis in beiden heutigen Fassungen wörtlich, die Version. Den Eintrag «Verlauf» gibt es nicht mehr. |
| OBF-01-AK14 | Start, Verlauf mit Einträgen | Ansehen | Titel «Start». Eine Karte mit drei Spalten: «Kürzel» (das eingestellte Kürzel und «halten und sprechen» oder «drücken und sprechen»), «Mikrofon» (Name, ein Klick öffnet dieselbe Auswahl wie AK05), «Statistik» (Anzahl «Wörter» und «Diktate»). Darunter die Überschrift «Verlauf» mit dem Suchfeld «Verlauf durchsuchen» und «Alles löschen», dann die Einträge nach Tag wie heute. Die drei grossen Karten und «Wörter pro Diktat» gibt es nicht mehr. |
| OBF-01-AK15 | Start | Einstellungen > Allgemein > Fenster: «Statistik auf der Startseite zeigen» ausschalten (heute «Statistik im Verlauf zeigen») | Die Spalte «Statistik» fehlt, die Karte hat zwei Spalten. |
| OBF-01-AK16 | Start, Verlauf mit Einträgen | Die Maus auf einen Eintrag stellen, oder mit der Tabulatortaste zu ihm gehen | «Einfügen» und «Kopieren» erscheinen an diesem Eintrag. Sie sind mit der Tastatur und mit VoiceOver erreichbar. Sonst zeigt ein Eintrag nur Text, Modus und Zeit. |
| OBF-01-AK17 | Aktualisiert auf die Version mit dieser Änderung | Aufs Symbol klicken, dann «Neu in Diktat» wählen | Solange die Neuigkeiten ungelesen sind, hat das Menü unter der Statuszeile die Zeile «Neu in Diktat», und der Eintrag in der Seitenleiste trägt einen Punkt. Die Neuigkeiten erscheinen im Hauptfenster. Sie nennen das neue Menü und die Startseite und sagen, wo sich «Erweitert» einstellen lässt (Einstellungen > Allgemein > Menüleiste). |

## Randfälle

| ID | Situation | Erwartetes Verhalten |
|---|---|---|
| OBF-01-RF01 | Die Einrichtung ist nicht abgeschlossen | Ein Klick aufs Symbol zeigt den Assistenten wie heute, in beiden Ansichten. Die gewählte Ansicht gilt danach. |
| OBF-01-RF02 | Kompakt, das Kürzel wird gedrückt, aber Modell oder KI-Einrichtung fehlen | Das Hauptfenster öffnet sich auf «Start» mit dem Hinweis, was fehlt. |
| OBF-01-RF03 | Kompakt, Kürzel im Modus «Drücken», «Aufnahme unten am Bildschirm zeigen» ist aus | Es öffnet sich nichts. Das Symbol zeigt die Aufnahme. Gestoppt wird mit dem Kürzel, mit Escape oder mit «Aufnahme stoppen». |
| OBF-01-RF04 | Kompakt, Diktat liegt nicht im Ordner Programme oder aktualisiert sich nicht selbst | Die Zeile «Nach Updates suchen …» fehlt. |
| OBF-01-RF05 | Das gewählte Mikrofon ist nicht angeschlossen | Das Untermenü zeigt es mit «Nicht angeschlossen», Zeile und Karte zeigen das Mikrofon des Systems. |
| OBF-01-RF06 | Der Verlauf ist ausgeschaltet oder leer | Die Karte zeigt «Kürzel» und «Mikrofon». Darunter steht «Verlauf ist aus» oder «Noch nichts im Verlauf» wie heute. |
| OBF-01-RF07 | Die Ansicht wird umgestellt, während eine Aufnahme oder Auswertung läuft | Sie läuft ungestört weiter. |
| OBF-01-RF08 | Kompakt, eine Audiodatei wird im Finder auf Diktat gezogen | Das Ergebnis erscheint im Hauptfenster unter «Audiodatei». |
| OBF-01-RF09 | Langer Mikrofonname, kleinstes Fenster | Der Name wird mit «…» gekürzt. Die Karte bricht nicht um und verdeckt nichts. |
| OBF-01-RF10 | Dunkles Erscheinungsbild, «Kontrast erhöhen» | Das Menü folgt dem System. Die Startseite ist in beiden lesbar. |
| OBF-01-RF11 | Kompakt, die Neuigkeiten sind nach einem Update ungelesen | Nichts öffnet sich von selbst. Es bleibt bei der Zeile im Menü und dem Punkt in der Seitenleiste. |

## Daten und Rechte

**Daten.** Neu ist eine Einstellung: die Ansicht der Menüleiste («Kompakt» oder «Erweitert»). Sie liegt bei den übrigen Einstellungen auf diesem Mac und verschwindet mit ihnen. Sonst entstehen keine Daten.

**Rechte.** Keine neuen Berechtigungen.

**Abhängigkeiten und Dienste.** Keine neuen. Keine externen Dienste, keine Kosten.

**Nur die Projektleitung.** Bilder von Diktat ausserhalb der App (Webseite, Beschreibung auf GitHub) zeigen danach das alte Fenster und müssten ersetzt werden.

**Nicht dabei.** Umbau der Ansicht «Erweitert». Neue oder umsortierte Seiten in den Einstellungen. Eigene Modi. Wegfall von «Erweitert» (späterer Entscheid). iOS.

**Entscheide der Projektleitung (03.12.2026).**
- Der Entwurf «Aufgeräumt» gilt als Richtung: kurzes Menü, Startseite mit Kopfzeile.
- Die Ansicht der Menüleiste lässt sich in den Einstellungen zwischen «Kompakt» und «Erweitert» (wie heute) umstellen.
- «Kompakt» ist der neue Standard (04.12.2026).

**Annahmen und offene Fragen.**
- Der Standard «Kompakt» gilt auch für alle, die Diktat schon haben. «Neu in Diktat» sagt ihnen, wo sich «Erweitert» einstellen lässt (Annahme zur Reichweite des Entscheids, AK01, AK17).
- «Glättung» bleibt im Menü, «Ton» steht nur noch in den Einstellungen unter Stil (Annahme aus der Antwort der Projektleitung auf die Empfehlung).
- Gegenüber dem Entwurf kommt die Zeile «Diktat starten» dazu (Annahme). Ohne sie liesse sich in «Kompakt» nur mit dem Kürzel diktieren.
- Der Datenschutzhinweis in der Seitenleiste behält seinen heutigen Wortlaut, auch den Satz zum Modell-Anbieter. Der Entwurf zeigt ihn kürzer (Annahme).
- «Wörter pro Diktat» entfällt (Annahme).
- In «Kompakt» öffnet sich ausser bei RF01 und RF02 nichts von selbst (Annahme).
- «Erweitert» bleibt vorerst. Ob es später wegfällt, entscheidet die Projektleitung.

**Referenzen.** Entwurf «Aufgeräumt» vom 03.12.2026 (Seite «Aufgeräumt» im Mockup «Diktat Hauptfenster Mockup»). Superwhisper 3.5.1 als Vorbild für den Aufbau von Menü und Startseite, übernommen sind nur Ideen.
