# hhgym-base – gemeinsame Basis der Pakete der Sammlung hhgym-tex

Wird von den Paketen selbst geladen; Nutzerinnen und Nutzer brauchen nur den
Ordner im TeX-Suchpfad (wie die übrigen Paketordner).

Gemeinsame Einstellungen für alle Pakete (in der Präambel oder im Dokument,
wirken bis zum Ende der Gruppe):

```latex
\hhgymset{language=auto}   % auto (folgt babel), de oder en
\hhgymset{solutions=true}  % Lösungen zeigen; \hhgymIfSolutions{mit}{ohne}
\hhgymset{print=bw}        % alle Farben als Graustufen (xcolor), print=color zurück
\tikzset{hhgym hidden/.style={densely dotted}}  % verdeckte Linien aller Pakete
```

| Datei | Inhalt |
|---|---|
| `hhgym-base.sty` | Brücke zwischen TeX und den Lua-Rechenkernen: LuaLaTeX rechnet direkt, pdfLaTeX über `texlua` (mit `-shell-escape`), sonst aus dem Cache eines früheren Laufs (MD5-Prüfung, Kopfzeile `\hhgymcachedhash{…}`) |
| `hhgym-base.lua` | Optionen zerlegen (`trim`, `splittop`, `stripbraces`, `parse`), Ausdrücke auswerten (`eval`, `mathenv`), `bool`, Zahlformat `fmt`, Warnungen, Cache-Kopfzeile |
| `hhgym-base-vec.lua` | Vektoren `{x,y,z}` und 3×3-Matrizen (Skalarprodukt, Kreuzprodukt, Drehungen, Newell-Normale, …) |
| `hhgym-base-complex.lua` | komplexe Zahlen (Funktionen und Zahlen mit Rechenzeichen für Formeln) |
| `hhgym-base-png.lua` | PNG-Dateien schreiben (Farbkarten, Fraktale) |
| `hhgym-base-view.lua` | gemeinsame 3D-Ansicht: Blickrichtung aus Azimut und Höhe (Bildachsen rechts/oben/zum Betrachter), Parallel- und Zentralprojektion, Umrechnung der tikz-3dplot-Winkel, `view={az}{el}` lesen (`View.angles`), Übergabe an luadraw (`View.luadraw` → `viewdir={az, 90-el}`) |
| `hhgym-base-curves.lua` | Kurvenkern: ebene Parameterkurven abtasten, Ableitungen, Tangente, Krümmung und Krümmungsmittelpunkt, Evolute, Abschneiden am Rechteck, Rollkurven (Hypo-/Epitrochoiden, Zahnstange); Kurvenstücke mit Ableitungen bis zur Ordnung 4 und Bogenlänge, abgeleitete Kurven (Evolvente, Parallel-, Fußpunkt-, Radialkurve, Inversion, Konchoide, Kaustik), Hüllkurven, implizite Kurven, Bézier-Ausgabe, Scheitel, Wendepunkte, Spitzen, Schnittpunkte, Fläche, Frenet-Dreibein; genutzt von hhgym-curves, hhgym-conics und hhgym-spirograph |
| `hhgym-base-csg.lua` | Boolesche Operationen mit Polyedern (Vereinigung, Durchschnitt, Differenz), Halbraumschnitte mit Schnittfläche, Durchdringungskurven, Zerlegung ebener Vielecke mit Löchern in konvexe Stücke; genutzt von hhgym-solids und hhgym-descriptive |
| `hhgym-base-astro.lua` | Astronomiekern: Julianisches Datum, Kalenderdatum, Sternzeit, Schiefe der Ekliptik, Präzession, Bahnelemente (Standish, JPL) und Planetenorte, Kleinkörper (JPL SBDB, eigene Elemente), Sonnenstand, Bildpunkt der Sonne, Koordinatenumrechnung |
| `hhgym-base-num.lua` | Numerik: Nullstellen (Brent), Integrale (Gauss-Kronrod), Differentialgleichungen (Dormand-Prince, Leapfrog), Splines, Spezialfunktionen (erf, Gamma, Bessel-Funktionen beliebiger Ordnung mit Nullstellen, Fresnel-Integrale, elliptische Integrale nach Carlson, Voigt-Profil, Lambert W), reproduzierbare Zufallszahlen, lineare und nichtlineare Anpassung (Levenberg-Marquardt) |
| `hhgym-base-units.lua` | Einheiten und Konstanten: Größen wie `1.2 Msun` oder `70 km/(s Mpc)` lesen, Dimensionsprüfung, Umrechnung, siunitx-Einheiten; Naturkonstanten (CODATA 2018, SI 2019) und Nominalwerte für Sonne, Erde, Jupiter (IAU 2015 B3); Referenzobjekte |
| `hhgym-base-plot.lua` | Ausgabe für pgfplots: Funktionen abtasten (auch logarithmisch, mit Lücken an Polstellen), `\addplot`-Koordinaten, Messpunkte mit Fehlerbalken, CSV lesen und schreiben |
| `hhgym-base-model.lua` | Modellregister: Modelle mit Parametern, Einheiten, Formel, Art (exakt, Näherung, empirisch, numerisch), Gültigkeitsbereich und Quelle |
| `hhgym-base-astrophys.lua` | Astrophysikalische Grundmodelle (Kepler, Kreisbahn- und Fluchtgeschwindigkeit, Gravitation, Strahlungsfluss, Hubble-Lemaître, Potenzgesetz, Gerade) und abgeleitete Größen von Himmelskörpern |
| `hhgym-base-observe.lua` | Beobachtungsplanung: Orte, Ziele (helle Sterne aus dem Yale Bright Star Catalogue, Messierobjekte, Körper des Sonnensystems, STARALT-Listen), Präzession, Höhe und Azimut, Luftmasse, Auf- und Untergänge, Kulmination, Dämmerung, beobachtbare Zeit |
| `hhgym-base-skydata.lua` | Daten der Sternkarte: 1630 Sterne bis 5ᵐ (BSC5), Sternbildlinien, -namen (deutsch, lateinisch, englisch) und Milchstraße aus d3-celestial (BSD-3, © 2015 Olaf Frohn) |
| `hhgym-base-stars.lua` | Sterne: Liste bekannter Sterne und Pulsare, bolometrische Korrektur, Farbindex und Temperatur, Hauptreihe (Masse-Leuchtkraft, Masse-Radius), Lane-Emden, Arnett-Modell, Anfangsmassenfunktion, Cepheiden; Modelle für pgfplots |
| `hhgym-base-lightcurves.lua` | Lichtkurven: Transit mit quadratischer Randverdunkelung (numerisch), Bahn nach Winn (2010), Kontakte, Phasenkurve, Bedeckungsveränderliche, Radialgeschwindigkeit, Pulsationsvorlagen, Masse-Radius von Planeten, schematische Transmissionsspektren |
| `hhgym-base-galaxies.lua` | Galaxien: Dichteprofile und Rotationskurven (NFW, Einasto, Burkert, pseudo-isotherm, SIS, Hernquist, Plummer, Jaffe, Exponentialscheibe nach Freeman), Halos aus M200 und c, Milchstraßenmodell, Sérsic, BPT-Trennlinien, Jeans-Masse, Schechter, Tully-Fisher |
| `hhgym-base-cosmology.lua` | Kosmologie: E(z), Entfernungen (Hogg 1999), Alter, Rückschauzeit, a(t) mit Rekollaps, Dichteentwicklung, Abbremsparameter, Horizont, Modelluniversen (Planck 2018 u. a.) |
| `hhgym-base-compact.lua` | Kompakte Objekte: Gravitationslinsen (Einsteinradius, Bilder, Verstärkung, Paczyński), Gravitationswellen-Chirp, TOV-Gleichungen mit stückweisen Polytropen (Read 2009), Weiße Zwerge (Nauenberg), effektives Potential |
| `hhgym-base-solar.lua` | Sonne: Fleckenzyklen (Hathaway, SILSO-Zyklen 1–25), Spörer-Gesetz, synthetisches Schmetterlingsdiagramm, differentielle Rotation, Randverdunkelung, isothermer Parker-Wind (Lambert W), Parker-Spirale |
| `hhgym-base-timezone.lua` | Zeitzonen nach IANA 2026f: Ortszeit, Sommerzeit und ihre Umstellung, Abkürzungen, Wochentag; genutzt von hhgym-geo und hhgym-astro |
| `hhgym-base-dem.lua` | Höhenraster lesen (eigenes Format, SRTM, GeoTIFF, ESRI ASCII), Höhe an einem Punkt, GPX- und CSV-Wege; genutzt von hhgym-geo |
| `hhgym-base-geodesy.lua` | UTM und Meldegitter (WGS 84), Meridiankonvergenz, Erdmagnetfeld (WMM2025), Horizont; genutzt von hhgym-geo |
| `hhgym-base-sundial.lua` | Sonnenuhren: Stundenlinien, Datumslinien und Schattenpunkt auf beliebigen Ebenen, analemmatische Uhr; genutzt von hhgym-astro |
| `hhgym-base-coordinates.lua` | Sternzeit (mittlere, scheinbare, Umkehrung), Umrechnung zwischen Horizont-, Stundenwinkel-, Äquator-, Ekliptik-, galaktischem und supergalaktischem System mit Präzession, Nutation und Aberration; genutzt von hhgym-astro |
| `hhgym-base-projection.lua` | Netzentwürfe der ganzen Kugel (Hammer, Mollweide, Plattkarte); genutzt von hhgym-geo und hhgym-astro |
| `hhgym-base-calendar.lua` | zwölf Kalender umrechnen, Osterdatum, Feiertage, Kalenderwoche; genutzt von hhgym-astro |
| `hhgym-base-resultlines.lua` | lange Ergebnisse von `\hhgym@luacall` für pdfLaTeX in Zeilen teilen |
| `hhgym-base-ephem.lua` | Mond (Meeus Kap. 47, vollständige Reihen), Sonne (VSOP87), Nutation, ΔT, Mondphasen und ihre Zeiten, Sonnen- und Mondfinsternisse, Konjunktionen, Oppositionen, größte Elongationen und Durchgänge, Galileische Monde (Meeus Kap. 44), Öffnung der Saturnringe, Saturnmonde zum Datum, Finsterniskarten (Erdellipsoid WGS 84) und Umstände am Ort, geozentrische Orte mit Lichtlaufzeit |
| `hhgym-base-orbits.lua` | Kepler-Bahnen (Ellipse, Parabel, Hyperbel), Kepler-Gleichung, Ort und Geschwindigkeit zur Zeit, Bahn aus Ort und Geschwindigkeit, Hohmann-Übergang, Roche-Potential, Lagrange-Punkte, Eggleton-Formel, Höhenlinien (Marching Squares), Bahnintegration im Feld mehrerer Massen |
| `hhgym-base-atomic.lua` | Resonanzlinien (λ, f, Γ nach Morton 2003) für 23 Ionen, Optiktiefe aus Säulendichte (Voigt), Äquivalentbreite und Wachstumskurve, Lyman-Kante, diffuse interstellare Bänder, Staubrötung (Cardelli et al. 1989, SMC), mittlere IGM-Absorption |
| `hhgym-base-relativity.lua` | Spezielle Relativitätstheorie mit c = 1: Lorentzfaktor, Addition von Geschwindigkeiten, Rapidität, Dopplerfaktor, Lorentz-Transformation zwischen beliebig bewegten und verschobenen Systemen, Raumzeitabstand; dieselben Funktionen für die Galilei-Transformation; genutzt von hhgym-relativity |
| `hhgym-base-schwarzschild.lua` | Schwarzes Loch ohne Drehung in Einheiten des Schwarzschild-Radius: Lichtkegel in drei Koordinaten, freier Fall, Kruskal- und Penrose-Koordinaten, Trichterfläche, Lichtwege, Bahnen, Uhren im Schwerefeld; genutzt von hhgym-relativity |
| `hhgym-base-waves.lua` | Wellenkern ohne Farben und Einheiten, für hhgym-waves und hhgym-lux: fortschreitende Wellen, Wellenberge, Wellengruppen, Reflexion, Überlagerung, Einhüllende, Knoten und Bäuche, Übergang zwischen Medien, Eigenfrequenzen, Schwebung, Dispersion; ebene Felder mehrerer Quellen (komplexe Amplitude), Gangunterschiedshyperbeln, Huygens-Konstruktion, Beugungsfeld hinter Öffnungen einer Wand, Brechung und Totalreflexion an einer Grenze, Feld einer bewegten Quelle, Strahlen bei ortsabhängiger Geschwindigkeit, Doppler-Effekt und Machkegel |
| `hhgym-base-oscillation.lua` | Schwingungen: gedämpfter und angetriebener Federschwinger (geschlossen), trockene Reibung, Fadenpendel mit beliebiger Auslenkung (Runge-Kutta, genaue Periode über K), eigene Bewegungsgleichung, Resonanz und Phasenverzögerung, gekoppelte Schwinger mit Eigenschwingungen; genutzt von hhgym-waves |
| `hhgym-base-modes.lua` | Eigenschwingungen: Biegestab mit freien, eingespannten und gestützten Enden, runde Membran, runde Platte mit drei Randarten, freie Rechteckplatte (Ritz-Verfahren), modifizierte Bessel-Funktion I beliebiger Ordnung; genutzt von hhgym-waves |
| `hhgym-base-signals.lua` | Signale: Fourier-Reihen, Linienspektren, diskrete Fourier-Transformation, Spektren von AM und FM, Hüllkurvendetektor, RC-Tiefpass, Quantisierung, Aliasing, Rekonstruktion; genutzt von hhgym-waves |
| `hhgym-base-basin.lua` | Wellengleichung auf einem Gitter (finite Differenzen): Becken mit Hindernissen, festen und offenen Rändern, ortsabhängiger Tiefe |
| `hhgym-base-chaos.lua` | Nichtlineare Schwinger: Duffing, Doppelpendel, Poincaré-Schnitte, Lyapunow-Exponent, Resonanzkurve |
| `hhgym-base-acoustics.lua` | Schallpegel, Kurven gleicher Lautstärke (ISO 226:2003), Hörschwelle, Frequenzgruppe, WAV-Dateien |
| `hhgym-base-seismic.lua` | Erdbebenwellen: Geschwindigkeiten nach PREM, Strahlen und Laufzeiten von P, S, PcP, ScS, PKP, PKIKP, SKS |
| `hhgym-base-expr.lua` | Ausdrücke für Mengen und Aussagen: in LaTeX, Wörtern oder Zeichen lesen (auch NAND, NOR, XNOR und `AB` für „A und B“), Wahrheitswerte für alle Grundbereiche, mit wählbaren Zeichen setzen; genutzt von hhgym-sets und hhgym-logic |
| `hhgym-base-sets.lua` | Mengen: unvollständige Anzahlen ergänzen und Widersprüche finden, Elemente einsortieren (Ausdrücke aus `hhgym-base-expr.lua`); genutzt von hhgym-sets |
| `hhgym-base-relations.lua` | Relationen aus Paaren oder Regeln lesen, Eigenschaften, Hüllen, Äquivalenzklassen, Abbildungen (injektiv, surjektiv), Verkettung, Hasse-Diagramm; Intervalle lesen und nach Mengenausdrücken verknüpfen; genutzt von hhgym-sets |
| `hhgym-base-spheres.lua` | Körper aus Kugeln (Schnitt, Vereinigung, Differenz): vorderste Fläche je Sehstrahl, sichtbare Kanten und Umrisse, Schnittebene, Volumen und Schwerpunkte der Teile; genutzt von hhgym-sets |
| `hhgym-base-regions.lua` | Bereiche zwischen geschlossenen Kurven (Ellipsen, Vielecke, abgerundete Rechtecke, glatte Kurven, Bézierpfade): Zerlegung in Bögen, Rand beliebiger Verknüpfungen ohne Clipping, Flächeninhalt, zusammenhängende Stücke, freieste Stelle für Beschriftungen, Verteilung mehrerer Punkte; Kurven aus mehreren Zügen und mit Selbstschnitten; genutzt von hhgym-sets |
| `hhgym-base-euler.lua` | Flächentreue Euler-Diagramme: Kreise oder Ellipsen zu gegebenen Anzahlen oder nur zur gewünschten Lage, erreichte Flächen und Abweichung; genutzt von hhgym-sets |
| `hhgym-base-inequalities.lua` | Punktmengen der Ebene aus Gleichungen und Ungleichungen: lesen, in Flächen, Bögen und Ecken zerlegen, entscheiden, welche Ränder und Ecken dazugehören; genutzt von hhgym-sets |
| `hhgym-base-divisors.lua` | Primfaktoren, Teiler, ggT und kgV, Faktoren auf Venn-Bereiche verteilen; genutzt von hhgym-sets und hhgym-arithmetic |
| `hhgym-base-heron.lua` | Heron-Verfahren für Quadratwurzeln: Näherungen als exakte Brüche, richtige Stellen, Rechtecke zeichnen; genutzt von hhgym-arithmetic |
| `hhgym-base-euclidean.lua` | euklidischer Algorithmus: Divisionskette, Vielfachsumme, Rechteck mit Quadraten auslegen, beides auch zeichnen; Zahl der Schritte, Kettenbrüche und Näherungsbrüche; genutzt von hhgym-arithmetic, hhgym-numerics |
| `hhgym-base-infinite.lua` | Unendliche Mengen: Wege durch das Gitter, n-tes Element und Platz in ℤ, ℕ×ℕ, ℚ oder den Werten eines Terms, Hilberts Hotel, Ziffern für das Diagonalverfahren; genutzt von hhgym-sets |
| `hhgym-base-upset.lua` | Schnittgrößen vieler Mengen aus Anzahlen, Elementen oder CSV-Umfragen, sortieren und filtern; genutzt von hhgym-sets |
| `hhgym-base-numbersets.lua` | Zahlen (auch in LaTeX) den Bereichen ℕ, ℤ, ℚ, ℝ, ℂ, ℍ zuordnen; genutzt von hhgym-sets |
| `hhgym-base-venn.lua` | Kurven für Venn-Diagramme mit drei bis sieben Mengen (Ellipsen, Venn, Edwards, Dreiecke, Sinuskurven, drehsymmetrisch, Carroll); genutzt von hhgym-sets |
| `hhgym-base-logic.lua` | Aussagenlogik: Terme vereinfachen (Quine-McCluskey, mit beliebigen Werten), Normalformen, Teilausdrücke, Syllogismen prüfen; genutzt von hhgym-logic und hhgym-sets |
| `hhgym-base-rational.lua` | Exakte Brüche: lesen (Brüche, Dezimalzahlen, Prozente), rechnen, vergleichen; bei zu großen Zahlen weiter mit Dezimalzahlen; genutzt von hhgym-stochastics und hhgym-arithmetic |
| `hhgym-base-term.lua` | Funktionsterme mit einer oder zwei Variablen: lesen (auch `2x`, `sin(x)`, `e^x`), auswerten, ableiten, als Formel setzen, Koeffizienten von Polynomen; genutzt von hhgym-numerics |
| `hhgym-base-interpolation.lua` | Kurven durch Punkte: dividierte Differenzen, Neville, Lagrange, Splines mit wählbaren Rändern, Akima, monoton, trigonometrisch, Tschebyscheff-Stellen, bilinear; genutzt von hhgym-numerics |
| `hhgym-base-ode.lua` | Differentialgleichungen Schritt für Schritt: explizite, implizite, symplektische und Mehrschrittverfahren mit Zwischensteigungen, Schrittweitensteuerung, Stabilitätsfunktion, Schießverfahren; genutzt von hhgym-numerics |
| `hhgym-base-matrix.lua` | Matrizen mit Brüchen: Gauß, Determinante, LR, Cholesky, QR, Näherungsverfahren, Eigenwerte; genutzt von hhgym-numerics |
| `hhgym-base-orthogonal.lua` | Gram-Schmidt, orthogonale Funktionensysteme mit Stützstellen, Kugelflächenfunktionen, Zernike-Polynome; genutzt von hhgym-numerics |
| `hhgym-base-optimize.lua` | Ausgleichsrechnung, Extremstellen, Simplexverfahren Schritt für Schritt; genutzt von hhgym-numerics |
| `hhgym-base-approx.lua` | Taylorreihen, Padé, Tschebyscheff-Entwicklung, CORDIC, π und e, Zufallsgenerator, FFT; genutzt von hhgym-numerics |
| `hhgym-base-pde.lua` | Wärmeleitung, Laplace-Gleichung und finite Elemente auf Gittern; genutzt von hhgym-numerics |
| `hhgym-base-freeform.lua` | Hermite-, Hobby- und Unterteilungskurven, Ausgleichssplines, Flächen; genutzt von hhgym-numerics |
| `hhgym-base-steps.code.tex` | Schritte einer Figur nebeneinander, als Film und auf Folien, fertige Filme (`\hhgym@newsteps`, `\hhgym@deffilm`); genutzt von hhgym-arithmetic und hhgym-numerics |
| `hhgym-base-floating.lua` | Rechnerzahlen (IEEE 754), Runden auf geltende Stellen, Auswerten von Termen mit gerundeten Zahlen, Intervallen und dualen Zahlen, Differenzenquotienten, Kahan-Summe; genutzt von hhgym-numerics |
| `hhgym-base-quadrature.lua` | Integrale numerisch: Riemann-Summen, Newton-Cotes-Formeln, Gauß, adaptiv, Monte Carlo, Romberg, uneigentliche und doppelte Integrale, Fehlerschranken; genutzt von hhgym-numerics |
| `hhgym-base-rootfinding.lua` | Nullstellenverfahren mit allen Zwischenschritten: Newton, Halley, Sekanten, Bisektion, Regula falsi, Illinois, Brent, Fixpunkte, Steffensen; Konvergenzordnung, Fehlerschranken, zwei Variablen; alle Nullstellen eines Polynoms (Weierstraß); genutzt von hhgym-numerics |
| `hhgym-base-place.lua` | Lage der Beschriftungen für alle Pakete: `pos` und `dist` lesen (`0.3 below`, `0.3 from B`, `x=2.5`, Winkel, Längen), Lage an Punkt und Kurve; für TikZ-Knoten mit `Pl.tikz`; genutzt von allen Paketen, die beschriften |
| `hhgym-base-table.lua` | Tabellen zeichnen, Textbreiten schätzen, Lücken auswählen; genutzt von hhgym-arithmetic und hhgym-numerics |
| `hhgym-base-numerals.lua` | Zahlen Ziffer für Ziffer: lesen (auch Perioden), runden, verschieben, in LaTeX setzen, Zahlwörter (de, en), römische Zahlen; genutzt von hhgym-arithmetic |
| `hhgym-base-written.lua` | schriftliches Rechnen: jede Ziffer mit Ort, Übertrag und Schritt, auch mit Komma, Rest, Periode, eingebautem Fehler und eindeutig lösbaren Klecksen, zu jeder Basis von 2 bis 36; genutzt von hhgym-arithmetic |
| `hhgym-base-radix.lua` | Zahlensysteme zu beliebiger Basis: lesen, umrechnen (auch Perioden), fortgesetztes Teilen, in LaTeX setzen; genutzt von hhgym-arithmetic |
| `hhgym-base-polynomial.lua` | Terme wie `2x`, `-3y^2`: Klammern ausmultiplizieren, zusammenfassen, in LaTeX setzen; genutzt von hhgym-arithmetic |
| `hhgym-base-pascal.lua` | zeichnet das Pascalsche Dreieck; genutzt von hhgym-arithmetic und hhgym-stochastics |
| `hhgym-base-probability.lua` | Zufallsexperimente: Wahrscheinlichkeiten aus unvollständigen Angaben, mehrstufige Experimente, Ereignisse wie `r=2` oder `sum>=10`, bedingte Wahrscheinlichkeit, Bäume in beliebiger Reihenfolge; genutzt von hhgym-stochastics |
| `hhgym-base-distributions.lua` | Verteilungen (30 Verteilungen von Bernoulli bis Vasicek, auch die nichtzentrale t-Verteilung, eigene Tabellen und Dichten): Wahrscheinlichkeit, beide Ränder, Quantile, Kennzahlen, Ereignisse als Vereinigung von Intervallen; genutzt von hhgym-stochastics |
| `hhgym-base-characteristics.lua` | Kenngrößen aller Verteilungen: Momente, Variationskoeffizient, Schiefe, Wölbung, Modus, Entropie, momenterzeugende, wahrscheinlichkeitserzeugende und charakteristische Funktion, dazu die Formeln in LaTeX; genutzt von hhgym-stochastics |
| `hhgym-base-inference.lua` | Beurteilende Statistik: Binomial-, Gauß-, t- und χ²-Test (Ablehnungsbereich, Fehler, Güte, p-Wert), Prognose- und Konfidenzintervalle (Wilson, Wald, Clopper-Pearson, Mittelwert), Stichprobenumfang; genutzt von hhgym-stochastics |
| `hhgym-base-combinatorics.lua` | Abzählen mit beliebig großen Zahlen: Fakultät, Binomialkoeffizient, Auswahlen mit und ohne Reihenfolge und Wiederholung, Anordnungen, Aufzählen aller Auswahlen; genutzt von hhgym-stochastics |
| `hhgym-base-simulation.lua` | Zufallsversuche: Ziehen aus beliebigen Verteilungen, Irrfahrt, Buffon, Ziegenproblem, Geburtstage, Sammelbilder, Verteilung einer Summe; genutzt von hhgym-stochastics |
| `hhgym-base-statistics.lua` | beschreibende Statistik: Kennzahlen, Quartile, Klassen, Korrelation, Regression; genutzt von hhgym-stochastics |
| `hhgym-base-markov.lua` | Markow-Ketten mit exakten Brüchen: Potenzen, Klassen, stationäre Verteilung, Grenzverteilung, Trefferwahrscheinlichkeit und mittlere Schrittzahl; genutzt von hhgym-stochastics |
| `hhgym-base-joint.lua` | zwei Zufallsgrößen: gemeinsame Verteilung mit exakten Brüchen, Ränder, bedingte Verteilungen, Kovarianz, Verteilung von Ausdrücken wie X+Y; zweidimensionale Normalverteilung mit Ereignissen, die durch Geraden begrenzt sind; genutzt von hhgym-stochastics |
| `hhgym-base-bayes.lua` | Vermutungen mit Beobachtungen schrittweise ändern (Satz von Bayes), konjugierte Beta-, Gamma- und Normalverteilung; genutzt von hhgym-stochastics |
| `hhgym-base-fit.lua` | Verteilungen an Daten anpassen (Maximum-Likelihood, Momente), Kolmogorow-Smirnow- und χ²-Anpassungstest, Punkte und Band für Q-Q-Diagramme; genutzt von hhgym-stochastics |
| `hhgym-base-samples.lua` | Stichproben vergleichen: z-, t-, Welch-, F-Test, Anteile, Korrelation, Vorzeichen- und Rangtests (exakt oder genähert), Varianzanalyse, Kruskal-Wallis; genutzt von hhgym-stochastics |
| `hhgym-base-timeprocess.lua` | Poisson-Prozess, Warteschlangen mit mehreren Schaltern und begrenzten Plätzen, Brownsche Bewegung: Kennzahlen, Wahrscheinlichkeiten, Simulation; genutzt von hhgym-stochastics |
| `hhgym-base-laws.lua` | Aussagen Schritt für Schritt in die disjunktive oder konjunktive Normalform umwandeln, mit Gesetzesnamen auf Deutsch und Englisch; genutzt von hhgym-logic |
| `hhgym-base-labels.lua` | Beschriftungen weichen Linien, Punkten und einander aus; genutzt von hhgym-relativity |
| `hhgym-base-worksheet.lua` | Aufgaben mit Zufallszahlen: Würfel mit fester Startzahl, Text, Bild, Lücken, Lösung und ganze Blätter aus einer Tabelle von Aufgabentypen; genutzt von hhgym-waves, hhgym-sets, hhgym-stochastics, hhgym-relativity und hhgym-euclid |
| `hhgym-base-film.code.tex` | Bildfolgen und Animationen (`\hhgym@newfilm` legt `\<name>Frames`, `\<name>Animate`, `\<name>Time` und `\<name>Frame` an) mit gemeinsamem, selbst gemessenem Ausschnitt; genutzt von hhgym-lux, hhgym-waves, hhgym-sets, hhgym-stochastics, hhgym-relativity, hhgym-euclid, hhgym-arithmetic und hhgym-numerics |
| `hhgym-base-draw.lua` | Hilfen für zeichnende Rechenkerne: eigene und TikZ-Optionen trennen, Zahlen, Bereiche, Listen, Punkte und Terme lesen, Funktionsgraphen als Bézierkurven mit Knicken und Sprüngen, Nulllinien auf einem Raster, PGF-Pfade, Knoten und Koordinaten ausgeben, Schalter `solution`; genutzt von hhgym-waves, hhgym-sets und hhgym-logic |
| `hhgym-base-listing.code.tex` | Listings mit Hervorhebung für LaTeX, tkz-euclide und tkz-elements: Stile `hhgym tkz` und `hhgym tkz lua`; genutzt von hhgym-euclid |
| `hhgym-base-radiation.lua` | Strahlung: Planck (Wellenlänge, Frequenz), Rayleigh-Jeans, Wien, Verschiebungsgesetz, Stefan-Boltzmann, Linienprofile (Gauß, Lorentz, Voigt), Doppler, Lambert-Beer; zusammengesetzte Spektren mit Liniendaten aus pgf-spectra (über kpse); Farben von Wellenlängen und Schwarzkörpern (aus `hhgym-base-color.lua`); Umrechnung Wellenlänge/Frequenz/Energie/Wellenzahl |
| `hhgym-base-color.lua` | Farben des Lichts: Wellenlänge (kräftig oder nach CIE 1931), Schwarzkörper, Spektrum; Normspektralwerte in 5-nm-Schritten, Farbort, Umrechnung XYZ/sRGB; genutzt von hhgym-lux und hhgym-base-radiation (hhgym-astro) |
| `hhgym-base-spectra.lua` | Lichter und Filter als Spektren: Normlichtarten, Schwarzkörper, LED, Laser, Spektrallampen, Formeln, Messdateien (Detektor, Untergrund, Referenz); Normfarbwerte, sRGB, CIELAB, Farbtemperatur, farbtongleiche Wellenlänge, Bradford-Anpassung |
| `hhgym-base-colordata.lua` | Tabellen dazu (Tageslicht, Leuchtstofflampen, LED, Zapfen; aus colour-science, BSD-Lizenz) |
| `hhgym-base-polarization.lua` | Polarisation mit Stokes-Vektoren und Müller-Matrizen; doppelbrechende Kristalle |
| `hhgym-base-optics.lua` | Strahlenoptik: Glaskatalog mit Sellmeier-Formeln, Brechungsgesetz, Fresnel-Formeln, Grenz- und Brewster-Winkel, Prisma, Matrizenoptik dicker Linsen, Abbildungsgleichung, Strahlverfolgung durch Strecken, Kreise und Kegelschnitte, Regenbogenwinkel, gekrümmte Strahlen bei veränderlicher Brechzahl; Beugung an Spalten, Lochblende und Kante im Fern- und Nahfeld, Gitterwinkel, dünne Schichten; genutzt von hhgym-lux |

Lua-Module werden in den Rechenkernen mit `require('hhgym-base-…')` geladen und
über kpathsea gefunden (unter LuaLaTeX und unter `texlua`).

Rechenkern eines Pakets aufrufen (TeX-Seite):

```latex
\RequirePackage{hhgym-base}
\edef\xy@hash{\hhgym@mdfive\xy@params}
\hhgym@luacompute{hhgym-xy}{run}{\unexpanded\expandafter{\xy@params},}
  {\xy@hash}{\jobname-xy}{\ifxy@cache}
\ifhhgym@valid \hhgym@input{\hhgym@texfile} \fi
```

Ausdrücke für `hhgym-base-expr.lua` unverändert übergeben: `\hhgym@query{hhgym-xy}{fun([==[A \cap B]==])}`
wie `\hhgym@luacall`; `\hhgym@freeze` schützt die Rechenzeichen in einer eigenen Gruppe.

Einzelne Lua-Rechnung mit Ergebnis als Text (z. B. für die Bibliothek solarsystem von hhgym-astro):

```latex
\hhgym@useluacall        % einmal in der Präambel des Pakets
\hhgym@luacall{hhgym-xy}{place('mars','2460390.5')}  % -> \hhgym@result
```

Unter pdfLaTeX stehen die Ergebnisse im Cache `\jobname.hhlc`; fehlt ein
Eintrag, rechnet `texlua` (braucht `-shell-escape`).

Lizenz: LPPL 1.3c oder später.
