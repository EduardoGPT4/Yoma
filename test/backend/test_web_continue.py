"""«Continúa donde lo dejaste» de la web de YomaTV: PHP real y SQLite local.

Se carga la app.php de una copia de la versión activa contra una base SQLite
temporal, que se crea con sus migraciones reales. No se usa ninguna base,
cuenta ni credencial real.
"""
import contextlib
import json
import os
import shutil
import sqlite3
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CURRENT = json.loads((ROOT / 'web/tv.yoma.site/private/current.json').read_text(encoding='utf-8'))['release']
RELEASE = ROOT / 'web/tv.yoma.site/releases' / CURRENT
USER = 1
# Episodios de 24 minutos: el 80 % llega a los 1152 s.
MINUTES = 1440.0

PROGRAM = r'''<?php
define('SEASON_BOOTSTRAPPED', true);
require $argv[1] . '/app.php';
// db() crea la base con las migraciones reales la primera vez.
$db = db();
echo json_encode($argv[2] === 'schema' ? [] : home_continue($db, (int) $argv[2]));
'''


class TestWebContinue(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not shutil.which('php'):
            raise unittest.SkipTest('PHP no está instalado')
        cls.folder = Path(tempfile.mkdtemp(prefix='yoma-continue-'))
        cls.program = cls.folder / 'continue.php'
        cls.program.write_text(PROGRAM, encoding='utf-8', newline='\n')
        # Copia sin datos del servidor: el catálogo inicial lo genera él.
        release = cls.folder / 'release'
        shutil.copytree(RELEASE, release, ignore=shutil.ignore_patterns('data', 'downloads', 'feeds', '*.local.php'))
        (release / 'data').mkdir()
        (release / 'data/season.json').write_text(json.dumps({'fetched_at': 0, 'anime': [{
            'slug': 'semilla', 'title': 'Semilla', 'synopsis': '', 'cover': 'https://cdn.example/s.jpg',
            'weekday': 1, 'latest': '1', 'published': '', 'start_date': None, 'season': 'otoño2026',
            'category': 'TV', 'active': 1, 'catalog_complete': 0, 'updated_at': 0}],
            'episodes': [{'slug': 'semilla', 'number': '1', 'number_value': 1, 'url': ''}]}), encoding='utf-8')
        cls.private = release / 'private'

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.folder, ignore_errors=True)

    def setUp(self):
        self.database = self.folder / f'{self._testMethodName}.sqlite'
        self.php('schema')
        self.now = 1_000_000
        with self.db() as c:
            c.execute("INSERT INTO sa1_users (id, name, email, password_hash, created_at) VALUES (?, 'Web', 'web@test', 'x', 0)", (USER,))
            for slug in ['frieren', 'kaiju']:
                c.execute("INSERT INTO sa1_anime (slug, title, synopsis, cover, weekday, latest, published, season, category, updated_at) VALUES (?, ?, '', 'https://cdn.example/c.jpg', 1, '5', '', 'otoño2026', 'TV', 0)", (slug, slug.title()))
                for n in range(1, 6):
                    c.execute("INSERT INTO sa1_episodes (id, slug, number, number_value, url) VALUES (?, ?, ?, ?, '')", (self.episode(slug, n), slug, str(n), n))

    @contextlib.contextmanager
    def db(self):
        # Confirma y cierra: en Windows un archivo abierto no se puede borrar.
        conn = sqlite3.connect(self.database, timeout=10)
        conn.row_factory = sqlite3.Row
        try:
            with conn:
                yield conn
        finally:
            conn.close()

    def php(self, user):
        env = {**os.environ, 'SEASON_WEB_SQLITE': str(self.database)}
        out = subprocess.run(['php', '-d', f'session.save_path={self.folder}', str(self.program), str(self.private), str(user)], capture_output=True, text=True, timeout=60, env=env)
        self.assertEqual(out.returncode, 0, out.stdout + out.stderr)
        return json.loads(out.stdout)

    @staticmethod
    def episode(slug, number):
        return (1 if slug == 'frieren' else 2) * 100 + number

    def play(self, slug, number, position, mode='first', duration=MINUTES):
        self.now += 60
        with self.db() as c:
            c.execute('INSERT OR REPLACE INTO sa1_playback (user_id, episode_id, mode, position, duration, session_key, sequence_no, updated_at) VALUES (?, ?, ?, ?, ?, ?, 1, ?)', (USER, self.episode(slug, number), mode, position, duration, '0' * 32, self.now))

    def watched(self, slug, number):
        with self.db() as c:
            c.execute('INSERT INTO sa1_watched (user_id, episode_id, watched_at) VALUES (?, ?, 0)', (USER, self.episode(slug, number)))

    def follow(self, slug, status='watching'):
        with self.db() as c:
            c.execute("INSERT INTO sa1_follow (user_id, slug, status, favorite, excluded, score, notes) VALUES (?, ?, ?, 0, 0, 0, '')", (USER, slug, status))

    def mal(self, slug, watched):
        with self.db() as c:
            c.execute("INSERT INTO sa1_mal_anime (mal_id, title, aliases, search_key, cover, media_type, start_date, airing_status, num_episodes, duration_seconds, genres, updated_at) VALUES (52991, 'Frieren', '[]', 'frieren', '', 'tv', '', 'finished_airing', 28, 1440, '[]', 0)")
            c.execute('INSERT INTO sa1_mal_links (user_id, slug, mal_id, confirmed) VALUES (?, ?, 52991, 1)', (USER, slug))
            c.execute("INSERT INTO sa1_mal_list (user_id, mal_id, status, watched, score, notes, source, sync_run, updated_at) VALUES (?, 52991, 'watching', ?, 0, '', 'mal', '', 0)", (USER, watched))

    def rewatch(self, slug, run='a' * 32):
        with self.db() as c:
            c.execute("INSERT OR REPLACE INTO sa1_watch_modes (user_id, slug, mode, revision, changed_at) VALUES (?, ?, 'rewatch', ?, 1)", (USER, slug, run))

    def cards(self):
        return {(row['slug'], row['number']): row for row in self.php(USER)}

    def test_half_watched_episode_keeps_its_position(self):
        self.play('frieren', 2, 600)
        card = self.cards()[('frieren', '2')]
        self.assertEqual(card['episode_id'], self.episode('frieren', 2))
        self.assertEqual(card['position'], 600)
        self.assertEqual(card['duration'], MINUTES)

    def test_episode_at_80_percent_offers_the_next_one(self):
        # 85 %: ya cuenta como visto aunque falten más de 10 s para el final.
        self.play('frieren', 2, MINUTES * 0.85)
        self.assertEqual(list(self.cards()), [('frieren', '3')])
        card = self.cards()[('frieren', '3')]
        self.assertEqual(card['episode_id'], self.episode('frieren', 3))
        self.assertNotIn('position', card)

    def test_just_below_80_percent_still_continues(self):
        self.play('frieren', 2, MINUTES * 0.79)
        self.assertEqual(list(self.cards()), [('frieren', '2')])

    def test_watched_mark_from_web_or_app_counts(self):
        # La app sincroniza el visto (sa1_watched), no la posición de la web.
        self.play('frieren', 2, 300)
        self.watched('frieren', 2)
        self.assertEqual(list(self.cards()), [('frieren', '3')])

    def test_mal_progress_counts_and_skips_covered_episodes(self):
        self.play('frieren', 2, 300)
        self.mal('frieren', 3)
        self.assertEqual(list(self.cards()), [('frieren', '4')])

    def test_next_episode_skips_watched_and_resumes_its_position(self):
        self.play('frieren', 4, 500)
        self.play('frieren', 2, MINUTES * 0.9)
        self.watched('frieren', 3)
        card = self.cards()[('frieren', '4')]
        self.assertEqual(card['position'], 500)

    def test_last_episode_watched_hides_the_anime(self):
        # Aunque esté en «Viendo» con un episodio anterior sin ver.
        self.follow('frieren')
        self.play('frieren', 5, MINUTES * 0.95)
        self.assertEqual(self.cards(), {})

    def test_latest_episode_decides(self):
        # El 2 quedó a medias, pero después se terminó el 3: se sigue con el 4.
        self.play('frieren', 2, 300)
        self.play('frieren', 3, MINUTES)
        self.assertEqual(list(self.cards()), [('frieren', '4')])

    def test_followed_anime_without_playback_starts_at_first_unwatched(self):
        self.follow('kaiju')
        self.watched('kaiju', 1)
        self.play('frieren', 1, 200)
        self.assertEqual(list(self.cards()), [('frieren', '1'), ('kaiju', '2')])

    def test_rewatch_ignores_the_original_progress(self):
        self.watched('frieren', 2)
        self.rewatch('frieren')
        self.play('frieren', 2, 400, mode='rewatch')
        self.assertEqual(list(self.cards()), [('frieren', '2')])
        with self.db() as c:
            c.execute('INSERT INTO sa1_rewatched (user_id, episode_id, run_id, watched_at) VALUES (?, ?, ?, 0)', (USER, self.episode('frieren', 2), 'a' * 32))
        self.assertEqual(list(self.cards()), [('frieren', '3')])

    def test_position_of_another_mode_is_ignored(self):
        self.rewatch('frieren')
        self.play('frieren', 2, 400, mode='first')
        self.assertEqual(self.cards(), {})

    def test_guest_has_nothing_to_continue(self):
        self.play('frieren', 2, 400)
        self.assertEqual(self.php(0), [])


if __name__ == '__main__':
    unittest.main()
