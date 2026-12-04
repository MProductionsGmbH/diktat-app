# Schnellere Diktate (`SCHN-01`)

Stand: Kriterien vom 04.12.2026, von der Projektleitung im Chat bestätigt («Ja, bauen»). Leichter Weg, keine Änderung an Daten, Rechten oder Abhängigkeiten.

**Wer und warum.** Wer beim Aufräumen oder in den KI-Modi einen Modell-Server auf dem eigenen Mac nutzt (Ollama, LM Studio), wartete nach jeder Pause mehrere Sekunden auf den Text, weil der Server das Modell erst laden musste. Eine Antwort mit einem verirrten `</think>` wurde verworfen, der Text blieb ungeglättet.

## Kriterien

| ID | Ausgangslage | Handlung | Erwartetes Ergebnis |
|---|---|---|---|
| SCHN-01-AK01 | Modell-Anbieter ist ein Server auf diesem Mac oder im lokalen Netz (`localhost`, `127.0.0.1`, `::1`, `*.local`), «KI-Modi» steht auf «Immer Modell-Anbieter» oder Apple Intelligence ist nicht verfügbar, das Diktat braucht ein Sprachmodell (Aufräumen «Mittel», «Stark», «KI-Schreibstil» oder ein KI-Modus) | Die Aufnahme startet | Diktat schickt dem Server eine Anfrage, die das Modell lädt: genau eine Nachricht «OK», höchstens ein Token Antwort, nichts vom Diktat |
| SCHN-01-AK02 | Wie AK01, aber eines davon trifft zu: Anbieter im Internet (OpenAI, Anthropic, Gemini, Mistral, OpenRouter, eigene Adresse ausserhalb des lokalen Netzes), das Diktat läuft über Apple Intelligence, Aufräumen steht auf «Leicht», oder an denselben Server ging mit demselben Modell in den letzten 60 Sekunden eine Anfrage raus (ein Diktat oder eine Anfrage zum Laden, auch wenn sie noch läuft oder gescheitert ist) | Die Aufnahme startet | Es geht keine solche Anfrage raus |
| SCHN-01-AK03 | Wie AK01, der Server läuft nicht oder antwortet mit einem Fehler | Die Aufnahme startet, der Nutzer diktiert | Das Diktat läuft wie ohne die Anfrage: keine Fehlermeldung wegen ihr, keine Verzögerung der Aufnahme |
| SCHN-01-AK04 | zurückgestellt | | Geplant war: Whisper fragt bei Aufnahmen bis 30 Sekunden nicht mehr zuerst nach der Sprache. Die Prüfung zeigte am Code von WhisperKit, dass die Sprache dann in jedem Fenster und bei jedem zweiten Versuch neu und mit Zufall bestimmt wird. Das ist der Fehler, den 0.1.16 für Mundart behoben hat. Der Zeitgewinn ist nicht gemessen. Der Entscheid der Projektleitung steht aus |
| SCHN-01-AK05 | Whisper, Sprache «automatisch» | Aufnahme beliebiger Länge | Unverändert zu 0.1.19: Die Sprache wird zuerst erfragt und gilt für die ganze Aufnahme. Über 30 Sekunden wird an Sprechpausen geschnitten |
| SCHN-01-AK06 | Whisper, Sprache fest gewählt | Aufnahme beliebiger Länge | Unverändert zu 0.1.19: Die gewählte Sprache gilt, kein Durchgang für die Sprache |
| SCHN-01-AK07 | Die Antwort des Modells enthält ein `</think>` ohne `<think>` davor | Diktat liest die Antwort | Der Text nach dem letzten `</think>` ist die Antwort. Steht danach nichts, ist es der Text davor, ohne das Tag |
| SCHN-01-AK08 | Die Antwort enthält einen ganzen Block `<think>…</think>` oder kein Tag | Diktat liest die Antwort | Unverändert zu 0.1.19 |

## Randfälle

- RF01: Zwei Diktate kurz nacheinander, das Modell lädt noch: Es geht nur eine Anfrage zum Laden raus.
- RF02: Prüfläufe der App (`-DiktatSnapshotDir` und die übrigen Werkzeugläufe) schicken keine Anfrage.
- RF03: Ein Diktat unter fünf Wörtern braucht kein Sprachmodell. Die Anfrage zum Laden ging dann umsonst raus, das ist hingenommen.

## Was nicht dazugehört

Die Transkription selbst (Whisper, Parakeet), die Meetings, Apple Intelligence und Anbieter im Internet. Keine neue Einstellung, kein neuer Text in der Oberfläche.

## Annahmen

- Ein Server, der vor weniger als 60 Sekunden gefragt wurde, hat sein Modell noch geladen (Ollama behält es standardmässig fünf Minuten).
- Nach einer gescheiterten Anfrage wird derselbe Server 60 Sekunden lang nicht geweckt. Das ist hingenommen.
