# hhgym-astro

**Himmel, Sterne und Strahlung in Diagrammen, die aus physikalischen Größen und echten Daten gerechnet werden.**

Astronomie in der Schule lebt von Bildern, die stimmen: Wo steht ein Stern
heute Abend? Wie hell ist eine Lichtkurve während des Transits? Welche Farbe
hat ein Stern mit 4000 K? hhgym-astro beantwortet solche Fragen im Dokument
selbst. Man gibt Größen mit ihren Einheiten an, etwa Masse, Temperatur, Datum
oder Ort, und das Paket rechnet daraus Diagramme, Himmelsansichten und
Zahlenwerte.

Der Kern kennt Naturkonstanten, Einheiten und Himmelskörper. Er zeichnet
Modellkurven, liest Messdaten aus CSV-Dateien, erzeugt nachvollziehbare
künstliche Messwerte für Aufgaben und passt Modelle an Daten an. Die
Fachgebiete liegen in Bibliotheken, von der Himmelskugel über Planetenbahnen
und Spektren bis zur Kosmologie. Jede Bibliothek nutzt denselben Rechenkern,
sodass zum Beispiel die Sonne in der Sternkarte, im Sonnenstandsdiagramm und
auf der Weltkarte an derselben Stelle steht.

Gedacht ist das Paket für Arbeitsblätter, Facharbeiten, Skripte und die
Vorbereitung von Beobachtungsabenden. Alle Diagramme sind gewöhnliche Bilder
von pgfplots und TikZ und lassen sich mit deren Mitteln ergänzen.

## Dokumentation

- Deutsch: [hhgym-astro-doc-de.pdf](hhgym-astro-doc-de.pdf)
- English: [hhgym-astro-doc-en.pdf](hhgym-astro-doc-en.pdf)

## Laden

```latex
\usepackage{hhgym-astro}
\usepackage[sky,radiation]{hhgym-astro}   % oder gleich mit Bibliotheken
\usetikzastrolibrary{solar}   % oder später in der Präambel
```

Übersetzen: `lualatex` (empfohlen) oder `pdflatex -shell-escape`. Ergebnisse
werden zwischengespeichert; danach reicht auch `pdflatex` ohne
`-shell-escape`.

## Bibliotheken

| Bibliothek | Inhalt |
|---|---|
| `sky` | Himmelskugel, Beobachtungsplanung, Sternkarte, Sonnenstand, Zeitgleichung |
| `radiation` | Planck-Kurven, Linienprofile, Spektren, Absorption, Farbbänder |
| `solarsystem` | Planeten zu jedem Datum, Mond, Finsternisse, Ereignisse, Monde von Jupiter und Saturn |
| `orbits` | Kepler-Bahnen, Potentiale, Übergänge, Lagrange-Punkte |
| `stars` | HR-Diagramm, Farben-Helligkeits-Diagramm, Pulsare, Sternmodelle |
| `lightcurves` | Transits, Bedeckungsveränderliche, Radialgeschwindigkeit, Transmissionsspektren |
| `galaxies` | Rotationskurven, Dichte- und Sérsic-Profile, BPT-Diagramme |
| `cosmology` | Friedmann-Modelle, Entfernungsmaße, Hubble-Diagramm |
| `compact` | Gravitationslinsen, Gravitationswellen, Neutronensterne, Schwarze Löcher |
| `solar` | Fleckenzyklus, Schmetterlingsdiagramm, Randverdunkelung, Parker-Spirale |
| `sundial` | Zifferblätter für Sonnenuhren aller Art, Bauplan, Schattenstab, wahre Ortszeit |
| `calendar` | Kalenderblätter, Mondkalender, Jahreskreis, Osterdatum, zwölf Kalender umrechnen |
| `coordinates` | Sternzeit, Koordinaten von Himmelskörpern, Umrechnung zwischen sechs Systemen mit Rechenweg |

## Benötigt

| Paket | wofür |
|---|---|
| [hhgym-base](../hhgym-base/) | gemeinsame Basis der Sammlung, wird selbst geladen |
| TikZ | zeichnet alles |
| pgfplots, siunitx | Diagramme und Zahlen mit Einheiten |
| [hhgym-sphere](../hhgym-sphere/) | nur für die Bibliothek `sky` |
| pgf-spectra | nur für die Bibliothek `radiation` |
| [hhgym-geo](../hhgym-geo/) | nur für Finsterniskarten |

Die Bibliothek `sky` hieß früher tikz-eqhz (Befehle `\eqhz…` heißen jetzt
`\sky…`), die Bibliothek `solarsystem` früher tikz-solarsystem.

## Herkunft und Lizenz

Die Bibliothek `sky` geht auf pst-eqhz zurück, die Bibliothek `solarsystem`
auf pst-solarsystem; beide sind für TikZ neu geschrieben, ohne PSTricks-Code.
Vorbild für die Beobachtungsplanung ist STARALT, die Spektren bauen auf
pgf-spectra von Hugo Gomes auf.

Idee und Entwicklung: Marcel Pietschmann und Peter Kreißig,
Heinrich-Hertz-Gymnasium Berlin. Programm und Dokumentation sind mit Hilfe von
[Claude](https://claude.ai) entstanden, dem KI-Assistenten von Anthropic.
Lizenz: LPPL 1.3c oder später.
