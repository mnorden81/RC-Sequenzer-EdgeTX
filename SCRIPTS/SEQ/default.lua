-- Beispiel-Ablaeufe fuer RC-Sequenzer-EdgeTX (Muster, an das eigene Modell anpassen)
-- Wird genommen, wenn es keine Datei /SCRIPTS/SEQ/<Modellname>.lua gibt.
--
-- Adressen in diesem Beispiel (eigene Sequenzer-Adressen, nicht die des Widgets):
--   8 = Multiswitch, Ausgaenge ueber MKan-Gruppe auf Adresse 8 gelegt
--   9 = Sound-Adresse des Soundmoduls (Bit 1-8 = Sound 1-8)
--
-- Bedingungen: {src="sa", op=">", val=0} mit Quellen wie bei getValue():
--   Schalter "sa".."sh" (-1024/0/1024), Logikschalter "ls1".., Kanaele "ch1"..,
--   Telemetrie z. B. "RQly", "RxBt". Mehrere: {all={...}} oder {any={...}}.

return {
  dest = 0,          -- CRSF-Ziel wie im Widget (ELRS 4: 0)
  refresh = 100,     -- Stand alle 1 s wiederholen (10-ms-Ticks)
  failsafe = {src = "RQly", op = "=", val = 0},  -- kein Link: Ablaeufe halten an
  shm = 7,             -- ShmVar 7-16 fuer das Widget "Sequenzer" (0 = aus)

  seqs = {
    {
      name = "Ablegen",
      start = {src = "sa", op = ">", val = 0},     -- SA nach unten
      onRelease = "reverse",                        -- SA zurueck: rueckwaerts
      steps = {
        {name = "Positionslichter an", t = 1, act = {{"sw", 8, 1, 1}}},
        {name = "Radar an, Pumpe hoch", t = 3, act = {{"sw", 8, 2, 1}, {"prop", 8, 4, 60, "r"}}},
        {name = "Horn lang", t = 2, act = {{"snd", 9, 1, 1.5}}},
        {name = "Pause", t = 1},
        {name = "Horn kurz, kurz", t = 2, act = {{"snd", 9, 2, 1.0}}},
        {name = "Diesel starten", t = 2, act = {{"snd", 9, 3, 0.5}}},
        {name = "Warten auf Gas", wait = {src = "ch1", op = ">", val = 50}, tmax = 30},
        {name = "Ansage, Pumpe aus", t = 1, act = {{"say", "/SOUNDS/de/leinen.wav"}, {"prop", 8, 4, 0, "r"}}},
      },
    },
    {
      name = "Feuerloeschboot",
      start = {src = "sb", op = ">", val = 0},
      onRelease = "off",                           -- SB zurueck: alles aus
      loop = -1, loopFrom = 2,                     -- endlos ab Schritt 2
      steps = {
        {name = "Blaulicht an, Pumpe hoch", t = 2, act = {{"sw", 8, 3, 1}, {"prop", 8, 4, 100, "r"}}},
        {name = "Werfer nach links", t = 3, act = {{"ch", 1, -80, "r"}}},
        {name = "Werfer nach rechts", t = 5, act = {{"ch", 1, 80, "r"}}},
        {name = "Werfer zur Mitte", t = 2, act = {{"ch", 1, 0, "r"}}},
      },
    },
    {
      name = "Anker werfen",
      start = {src = "sc", op = ">", val = 0},
      abort = {src = "RxBt", op = "<", val = 6.4},  -- Akku leer: abbrechen
      steps = {
        {name = "Glocke", t = 3, act = {{"snd", 9, 4, 0.5}, {"haptic"}}},
        {name = "Ankerwinde", t = 6, act = {{"snd", 9, 5, 5.5}}},
        {name = "Ankerlicht an, Radar aus", t = 1, act = {{"sw", 8, 5, 1}, {"sw", 8, 2, 0}}},
      },
    },
    {
      -- Modell-Elemente: L10 muss im Modell ein Logikschalter vom Typ "Sticky" sein.
      -- Mischer Kran-Kanal: Quelle SQ2, Modus "Ersetzen", Schalter L10 -> der
      -- Ablauf uebernimmt den Kran und gibt ihn danach wieder frei. GV1 z. B. als
      -- Gewicht einer Mischerzeile (Hydraulik-Drehzahl).
      name = "Kran laden",
      start = {src = "sd", op = ">", val = 0},     -- SD nach unten
      onRelease = "off",                           -- SD zurueck: aus, L10/GV1 wie vorher
      steps = {
        {name = "Kran uebernehmen", t = 1, act = {{"ls", 10, 1}, {"ch", 2, 0}, {"timer", 2, "reset"}}},
        {name = "Hydraulik hoch, ausfahren", t = 4, act = {{"gv", 1, 100, "r"}, {"ch", 2, 80, "r"}}},
        {name = "Halten", t = 3},
        {name = "Einfahren", t = 4, act = {{"ch", 2, 0, "r"}, {"gv", 1, 0, "r"}}},
        {name = "Kran freigeben", t = 1, act = {{"ls", 10, 0}}},
      },
    },
  },
}
