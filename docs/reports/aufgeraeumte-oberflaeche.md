# Prüfbericht Aufgeräumte Oberfläche

## `OBF-01`

Durchlauf 1 bis 5 vom 04.12.2026, geprüft gegen `docs/specs/aufgeraeumte-oberflaeche.md`, Prüfer Anforderungen und Skeptiker (Durchlauf 1), Skeptiker (Durchlauf 2 bis 5, nur das Geänderte und die Regression). Ergebnisse unverändert von den Prüfern. Geprüft wurde mit dem Prüflauf der App, der Bilder und das Menü als Text in einen Wegwerfordner schreibt, und mit eigenen Programmen der Prüfer, nie mit den echten Daten. Klicks, Tastatur und Aufnahmen waren in dieser Umgebung nicht möglich.

**Bestanden (an der App gesehen).** AK01, AK02 (ohne «Nach Updates suchen …», siehe RF04), AK03 (Bilder der Ansicht «Erweitert» pixelgleich mit v0.1.18, in Allgemein kommt nur der Abschnitt «Menüleiste» dazu), AK12, AK13 (sichtbare Fassung des Datenschutzhinweises pixelgleich), AK14 (Anzeige), AK17 (Zeile im Menü, Punkt in der Seitenleiste, Text der Neuigkeiten), RF04, RF05 (echter Zustand dieses Macs: Untermenü «Nicht angeschlossen» mit Haken und grau, Zeile und Karte zeigen das Mikrofon, das tatsächlich aufnimmt).

Ohne Fund versucht hat der Skeptiker: Prüflauf deutsch und englisch (alle 28 neuen Texte sind übersetzt), Einstellungsdatei mit fehlendem, leerem und unsinnigem Wert für die Ansicht (ergibt «Kompakt», die übrigen Werte bleiben), alle Hinweise gleichzeitig, Aufnahme und Auswertung zugleich, kein Mikrofon, leere, 300 Zeichen lange, arabische und Emoji-Mikrofonnamen, Verlauf aus, leer und sehr gross, «Kontrast erhöhen» hell und dunkel. Das Menü enthält nie diktierten Text (AK12).

## Nicht bestanden

| Spec-ID | Schritte zum Nachstellen | Erwartet | Tatsächlich | Schweregrad |
|---|---|---|---|---|
| RF09, AK14 (N1) | Fenster auf Mindestgrösse 880 x 580, eigenes Kürzel mit drei Tasten (zum Beispiel «⌥ + ⌘ + Space»), Statistik an | Die Kopfkarte bricht nicht um, die Spalte «Mikrofon» zeigt den Namen | Die Überschrift «Mikrofon» brach buchstabenweise um, der Name schrumpfte auf «H…» oder fehlte, die Karte wurde höher. Mit «fn» und im Fenster in Standardgrösse trat es nicht auf | Wichtig, behoben, siehe unten |
| Lücke in der Spec bei AK07 (N2, aus dem Code gelesen) | Kompakt, Modus «Halten». Menü > «Diktat starten», sprechen, zum Beenden das Kürzel drücken und loslassen | Das Gesprochene landet als Text | Das Kürzel begann eine neue Aufnahme und warf die laufende weg | Wichtig, im Code behoben, nicht durch Ausführen geprüft |

Nachprüfung zu N1 (Durchlauf 2 bis 4): Die Kopfkarte bricht nicht mehr um, «Mikrofon» steht nie mehr senkrecht, der Name bleibt mit «…» sichtbar. Nachgestellt mit den Dateien des Projekts als Bild, 12 und 20 Kombinationen bei Fensterbreiten von 880 bis 2560, mit und ohne Statistik, Kürzel bis 30 Zusatztasten, Name mit 63 Zeichen, siebenstellige Wörterzahl, leerer Name, hell und dunkel. Die Rechnung der Spaltenbreiten hielt in 300'000 Zufallsfällen und mit Grenzwerten (Summe gleich Breite, nie negativ, bei Enge gibt zuerst nur die Spalte «Mikrofon» nach). Die erste Korrektur kürzte im kleinsten Fenster mit Standardeinstellungen auch «halten und sprechen» und «Wörter» (Durchlauf 2), die zweite kürzte bei sehr langen Kürzeln die Taste statt des Hinweises (Durchlauf 3). Durchlauf 4 nach der dritten Korrektur: Die Taste steht in allen nachgestellten Fällen ganz, gekürzt wird nur der Hinweis, immer mit «…». Die 20 Fälle zeigen keine Regression, keine neuen Funde.

Nachprüfung zu N2 (Durchlauf 2): Laut Code beendet das Kürzel im Modus «Halten» eine per Menü gestartete Aufnahme, statt sie zu verwerfen, das Loslassen danach tut nichts. Kürzel halten ohne Menü, Wechsel des Modus mit gehaltener Taste, Modus «Drücken», Escape und der Start aus dem Fenster der Menüleiste sind unverändert. Kein automatischer Test deckt diese Stelle ab.

**Nicht prüfbar.**
- AK04, AK07, AK08, AK09, AK10, RF01, RF03, RF07, RF08, RF11: brauchen Klicks, Kürzel, eine Aufnahme oder eine Dateiauswahl.
- AK05, AK06: Die Anzeige stimmt (Wert rechts, Haken, die vier Stufen). Die Wirkung einer Wahl ist nicht prüfbar.
- AK11, RF02: Die Zustände lassen sich nicht herstellen. Gesehen ist ein Hinweis mit Schaltfläche oben auf «Start». Rangfolge und Text der Statuszeile sind durch die automatischen Tests abgedeckt.
- AK13: Die zweite Fassung des Datenschutzhinweises erscheint in keinem Bild.
- AK15: Der Schalter «Statistik auf der Startseite zeigen» lässt sich nicht umlegen. Die Logik ist durch die automatischen Tests abgedeckt.
- AK16: Gesehen sind die Zeile ohne Schaltflächen und ein Bild mit erzwungenen Schaltflächen «Einfügen», «Kopieren» und Löschen. Maus, Tabulator und VoiceOver sind nicht prüfbar.
- RF06, RF10: In der App nur teilweise gesehen (dunkel lesbar). Leerer Verlauf und «Kontrast erhöhen» hat der Skeptiker mit einem eigenen Programm aus den Dateien des Projekts gerendert, ohne Fund. Das Aussehen des echten Menüs hat niemand gesehen, nur seine Zeilen als Text.

**Tests.** `xcodebuild … test`. Durchlauf 1: 322 gelaufen, 0 fehlgeschlagen, Build erfolgreich. v0.1.18 hatte 297, neu sind 21 in `CompactMenuTests.swift` und 4 in `HistoryOverviewTests.swift`. Durchlauf 2: 326 gelaufen, 0 fehlgeschlagen. Durchlauf 3: 327 gelaufen, 0 fehlgeschlagen. Durchlauf 5: 329 gelaufen, 0 fehlgeschlagen, Prüflauf der App ohne Fehler, das Menü als Text unverändert. Neu seit v0.1.18 sind damit 32 Tests.

**Rechte.** Entfällt, das Feature kennt keine Rollen. Der Verbotsfall AK12 (kein diktierter Text im Menü) ist bestanden.

**Auffälligkeiten.**
- Hinweis aus Durchlauf 1, auf Wunsch der Projektleitung behoben: Ein zu kurzer Druck aufs Kürzel oder Halten ohne zu sprechen («Keine Aufnahme erkannt») stand in «Kompakt» als «Diktat fehlgeschlagen» in der Statuszeile und auf «Start». Durchlauf 5: behoben. Nach dieser Meldung blinkt nur das Symbol, wie in v0.1.18. Stille vom Mikrofon, Fehler der Transkription und ein Fehler beim Start der Aufnahme bleiben als Hinweis stehen. Die Meldung stimmt deutsch und englisch mit dem Katalog überein.
- Hinweis aus Durchlauf 1, auf Wunsch der Projektleitung behoben: «Meeting starten …» zeigte ein früher geöffnetes Meeting statt der Startansicht. Durchlauf 5, aus dem Code gelesen: behoben. Ein offenes Ergebnis wird geschlossen und bleibt in der Liste, bei einem fehlgeschlagenen verschwindet die Meldung und die Aufnahme bleibt als «Noch nicht ausgewertet», ein laufendes oder gerade ausgewertetes Meeting wird nicht berührt. Verloren geht nur ein angefangener, nicht bestätigter Titel oder Name im Ergebnis, wie bei «Zurück».
- Hinweis, offen, Lücke in der Spec: Auch eine lange Aufnahme, aus der kein Text entsteht (zum Beispiel falsches oder sehr leises Mikrofon), meldet «Keine Aufnahme erkannt» und hinterlässt darum keinen Hinweis, nur das Blinken. So verhält sich v0.1.18 beim Kürzel auch.
- Hinweis, offen, aus dem Code gelesen: Nach einem echten Fehler bei einem Diktat per Kürzel zeigt die Seite «Start» den Hinweis «Diktat fehlgeschlagen» auch in der Ansicht «Erweitert». Der Prüfer führt das unter AK03. Anmerkung vom Bau: Das Fenster der Menüleiste zeigt ihn nicht, nur die neue Seite «Start» im Hauptfenster, die es in beiden Ansichten gibt.
- Hinweis, offen: Im kleinsten Fenster (880 bis etwa 920 breit) wird «drücken und sprechen» mit «…» gekürzt, wenn das Kürzel nicht «fn» ist und die Statistik vier- oder fünfstellig. Mit «fn» und ab Standardgrösse steht alles ganz. Der Name des Mikrofons wird in diesem Fenster zuerst gekürzt («MacBook…»), das erlaubt RF09.
- Hinweis, offen, aus dem Code gelesen, bestand schon vor OBF-01: Im Modus «Halten» verwirft das Kürzel weiterhin eine Aufnahme, die per Klick auf der Seite «Modi» oder im Fenster der Menüleiste gestartet wurde. Die Korrektur zu N2 deckt nur das Menü ab.
- Hinweis, aus dem Code gelesen: Ein Antippen von fn unter 0.15 Sekunden beendet eine per Menü gestartete Aufnahme nicht, sie läuft weiter (kein Verlust).
- «Neu in Diktat»: Der Eintrag «Mundart und Schweizer Schreibweise» wurde entfernt, das verlangt die Spec nicht. Die Seite heisst «Neu in Diktat 0.1.18», bis die Version der App angehoben ist.
- Keine gelöschten oder abgeschwächten Tests, keine Änderung an Lockfiles, CI, Build-Skripten oder Regeldateien. `project.yml` hat eine Zeile mehr (`CompactMenu.swift` im Testziel).
- Zum Vorgehen: Die 25 Tests aus Durchlauf 1 entstanden vor dem Code, liefen aber nicht zuerst rot. Die Tests zu N1 liefen zuerst rot. Die Tests zu «Keine Aufnahme erkannt» ebenfalls. Die Korrekturen zu N2 und zu «Meeting starten …» haben keinen Test.

**Für die Projektleitung.** Keine Spec-ID ist nachweislich nicht bestanden, die zwei wichtigen Funde und die zwei Hinweise aus Durchlauf 1 sind behoben. Der Freigabe im Weg steht, was hier niemand ausführen konnte: Klicks im Menü, Kürzel, Tastatur und VoiceOver, also AK04 bis AK11, AK15, AK16 und die Korrekturen zum Kürzel und zu «Meeting starten …». Das braucht einen kurzen Lauf von Hand in der gebauten App.
