# Prüfbericht Schnellere Diktate

## `SCHN-01`

Durchlauf 1 und 2 vom 04.12.2026, geprüft gegen `docs/specs/schnellere-diktate.md`, Prüfer Anforderungen (Durchlauf 1 und 2) und Skeptiker (Durchlauf 1). Ergebnisse unverändert von den Prüfern. Geprüft wurde mit eigenen Programmen der Prüfer, die die Dateien des Projekts ausführen, mit einem eigenen Server auf diesem Mac, der mitschreibt, was ankommt, und mit dem laufenden Ollama (`qwen3.8:27b-mlx`), nie mit den echten Daten. Klicks, Kürzel und Aufnahmen waren in dieser Umgebung nicht möglich.

**Bestanden (durch Ausführen, Durchlauf 2).** AK01, AK02, AK03, AK05, AK06, AK07, AK08, RF01.

**Zurückgestellt.** AK04, siehe unten.

## Nicht bestanden

| Spec-ID | Schritte zum Nachstellen | Erwartet | Tatsächlich | Schweregrad |
|---|---|---|---|---|
| AK02 (Durchlauf 1) | Lokaler Server, zuvor kein Kontakt. Ein Diktat fragt den Server an, die Antwort läuft noch oder ist ein Fehler 500. Gleich darauf startet die nächste Aufnahme | Keine Anfrage zum Laden, der Server wurde eben angefragt | Eine Anfrage zum Laden ging raus, weil der Kontakt erst nach einer erfolgreichen Antwort vermerkt wurde | Wichtig, behoben |
| AK04 (Durchlauf 1) | Whisper, Sprache automatisch, Aufnahme bis 30 Sekunden | Laut erster Fassung der Spec: kein eigener Durchgang für die Sprache | Ausgeführt wie verlangt, ausser bei 29.4 bis 30 Sekunden (das Polster von zweimal 0.3 Sekunden schob sie über die Grenze). Der Skeptiker las dazu in WhisperKit, dass die Sprache ohne den Durchgang in jedem Fenster und bei jedem zweiten Versuch neu und mit Zufall bestimmt wird, auch bei kurzen Aufnahmen. Die Änderung wirkte ausserdem auf die Meetings, die nicht zur Spec gehören | Wichtig, falls es bei kurzen Mundart-Diktaten zutrifft (vermutet, nicht nachgestellt). Zurückgenommen |

Nachprüfung zu AK02 (Durchlauf 2): Beide Fälle ergeben keine Anfrage zum Laden mehr. Zwei Starts gleichzeitig, 400 Aufgaben gleichzeitig in sieben Runden, 64 Threads in vier Runden und 190 Starts mit 10 Diktaten durcheinander ergeben je genau eine Anfrage. Mit echter Uhr gehen Anfragen nur bei 0 und 62 Sekunden raus.

Nachprüfung zu AK04 (Durchlauf 2): Die Änderung ist zurückgenommen. Was Diktat von WhisperKit verlangt, ist für acht Längen von 5 bis 90 Sekunden und drei Sprachen in beiden Wegen (Diktat und Meetings) gleich wie in 0.1.19. An `WhisperDictation.swift` hat sich nur ein Kommentar geändert.

**Nicht prüfbar.**
- AK01, AK02, AK03, RF01, RF03, Teil «Die Aufnahme startet»: Wann die Anfrage ausgelöst wird (Stufe des Aufräumens, KI-Modus, «Immer Modell-Anbieter», Apple Intelligence), liegt in `AppState.warmUpLocalModel`. Das braucht Kürzel oder Klick und ein Mikrofon. Ausgeführt ist, was danach geschieht.
- AK01: ob ein hinterlegter Schlüssel mitgeschickt wird. Der Schlüsselbund war für die Prüfer gesperrt.
- AK05, AK06: was das echte Whisper-Modell mit den Angaben macht. Geprüft ist, was Diktat verlangt.
- RF02: Der Prüflauf `-DiktatSnapshotDir` baut keine Netzverbindung auf (226 Abfragen in 37 Sekunden), er startet aber auch keine Aufnahme.

**Tests.** `xcodebuild … test`. Durchlauf 1: 339 gelaufen, 0 fehlgeschlagen, Build erfolgreich. Durchlauf 2: 340 gelaufen, 0 fehlgeschlagen, Build erfolgreich. v0.1.19 hatte 329, neu sind 11 in `FasterDictationTests.swift`.

**Messung am echten Ollama (18 GB, Modell entladen).** Ohne Anfrage zum Laden wartet ein Diktat 1.8 bis 2.2 Sekunden auf den KI-Schritt, beim ersten Aufruf nach längerer Zeit 6.7 Sekunden. Nach abgeschlossener Anfrage zum Laden sind es 0.4 bis 0.9 Sekunden. Kommt das Diktat, während das Modell noch lädt, sind es 1.8 Sekunden, also nie länger als vorher. Die Anfrage zum Laden selbst dauert 1.4 bis 2.3 Sekunden und läuft, während der Nutzer spricht.

**Rechte.** Entfällt. Der Verbotsfall AK02 (Anbieter im Internet bekommen keine Anfrage zum Laden) ist bestanden, auch für 40 Formen von Adressen, die sich als lokal ausgeben.

**Auffälligkeiten.**
- Hinweis, offen: Nach einem verirrten `</think>` kann ein Rest übrig bleiben, wenn nach dem Tag nur ein Satzzeichen oder ein angefangener Denkblock steht (zum Beispiel `Die Antwort.</think>.` ergibt `.`). Beim Aufräumen bleibt dann der Text wie diktiert, die KI-Modi würden den Rest einfügen. In über 100 echten Anfragen der Prüfer und des Baus an Qwen3.8 kam ein verirrtes Tag einmal vor, in der Form «Antwort, Tag, Antwort».
- Hinweis, offen: Nach einer gescheiterten Anfrage wird derselbe Server 60 Sekunden lang nicht geweckt. Wer Ollama erst nach dem ersten Diktat startet, wartet beim nächsten wie in 0.1.19. Dasselbe gilt, bis eine zurückgestellte Systemuhr aufgeholt hat.
- Hinweis, offen, zweiter Teil vermutet: Ein Server auf `localhost`, der ins Internet weiterleitet (ein Cloud-Modell in Ollama, ein Proxy), bekommt die Anfrage zum Laden auch, höchstens eine pro Minute und ohne Inhalt des Diktats.
- Hinweis, offen, aus dem Code gelesen: Die Schaltfläche «Nochmal» nach einem Fehler startet die Aufnahme ohne Anfrage zum Laden.
- Hinweis aus Durchlauf 1, mit dem Fund zu AK02 behoben: Viele gleichzeitige Starts schickten zwei bis drei Anfragen statt einer.
- Keine gelöschten oder abgeschwächten Tests, keine Änderung an Lockfiles, CI, Build-Skripten, Regeldateien oder `project.yml`.
- Kein automatischer Test deckt `AppState.warmUpLocalModel` ab.
- Zum Vorgehen: Alle 11 Tests liefen zuerst rot. Mit AK04 entfielen drei Tests und eine Hilfsdatei, die in diesem Bau entstanden waren.

**Für die Projektleitung.** Sieben von acht Kriterien sind bestanden, AK04 ist zurückgestellt und braucht einen Entscheid. Sein Zeitgewinn ist nicht gemessen, sein Risiko für kurze Mundart-Diktate nicht nachgestellt. Beides liesse sich mit dem Whisper-Modell und einigen Aufnahmen klären. Von Hand zu prüfen bleibt, dass die Anfrage beim Start einer echten Aufnahme rausgeht.
