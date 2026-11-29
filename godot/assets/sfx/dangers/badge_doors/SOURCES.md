# Sources: the Annex's badge doors

No files. Every sound of the badge doors is made in code, from arithmetic, when a door is first built on a screen
(client/dangers/badge_doors_view.gd, the functions named below). Nothing recorded, nothing downloaded, no service.
The noise in them comes from a fixed little generator in that file, so every screen makes the very same samples.

- buzz (buzz_stream): the buzzer before every shut. A 60 Hz square and a 120 Hz saw through a two-pole filter that
  opens as it goes, rising in level, cut dead at the shut. As long as the warn (1.5 s by default; 1 s after a hold).
- shut (shut_stream): the leaf sliding across (low band of filtered noise) and the magnetic lock's clunk at its end
  (a 62 Hz thump, a 118 Hz knock and a short metal ring).
- chirp (chirp_stream): two short rising chirps, 2.2 to 2.6 kHz, a second before it opens.
- clack (clack_stream): the lock letting go (a sharp noise click and a 900 Hz knock) and the leaf sliding back.
- beep (beep_stream): the reader's single 1.76 kHz beep, once a second while somebody holds the door. Quiet and
  short-reaching, so it never masks the Temp's stapler.
- badge (badge_stream): the reader accepting the Temp's badge, a 1.32 kHz then 1.98 kHz two-tone beep, before the
  clack of a door that opens for it.
- denied (denied_stream): two short low 330 Hz tones (a sine with a little square), on the screen of a player who
  walks into a shut leaf only.
- bump (bump_stream): the leaf's rubber edge pushing against whoever holds the door, a soft 85 Hz and 140 Hz thud with
  a little low noise, once a second with the beep.

Each stream's loudness is set in the stream to its category's band (client/dangers/kind_view.gd), and the test
checks the buzzer by K-weighted loudness and every stream's true peak (test_danger_badge_doors.gd).
