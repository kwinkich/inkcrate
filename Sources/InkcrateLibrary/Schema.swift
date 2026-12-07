import Foundation

/// Schema v1. Every statement is idempotent inside its migration; destructive
/// changes require a new migration and a backup.
enum Schema {
    static let v2 = """
    ALTER TABLE albums ADD COLUMN duration_ms INTEGER NOT NULL DEFAULT 0;
    UPDATE albums SET duration_ms = (
        SELECT COALESCE(SUM(duration_ms), 0) FROM tracks
        WHERE album_id = albums.id AND unavailable = 0
    );
    """

    static let v1 = """
    CREATE TABLE folders (
        id TEXT PRIMARY KEY NOT NULL,
        path TEXT NOT NULL,
        bookmark BLOB,
        added_at REAL NOT NULL,
        last_scan_at REAL
    );

    CREATE TABLE artists (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        sort_name TEXT NOT NULL,
        UNIQUE(name)
    );

    CREATE TABLE albums (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        sort_title TEXT NOT NULL,
        album_artist_id INTEGER NOT NULL REFERENCES artists(id) ON DELETE CASCADE,
        year INTEGER,
        genre TEXT,
        art_hash TEXT,
        track_count INTEGER NOT NULL DEFAULT 0,
        disc_count INTEGER NOT NULL DEFAULT 1,
        UNIQUE(title, album_artist_id)
    );

    CREATE TABLE tracks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        folder_id TEXT NOT NULL REFERENCES folders(id) ON DELETE CASCADE,
        path TEXT NOT NULL,
        title TEXT NOT NULL,
        sort_title TEXT NOT NULL,
        artist_id INTEGER NOT NULL REFERENCES artists(id) ON DELETE CASCADE,
        album_id INTEGER NOT NULL REFERENCES albums(id) ON DELETE CASCADE,
        track_no INTEGER,
        disc_no INTEGER,
        duration_ms INTEGER,
        format TEXT NOT NULL,
        bitrate INTEGER,
        sample_rate INTEGER,
        channels INTEGER,
        size INTEGER NOT NULL,
        mtime REAL NOT NULL,
        art_hash TEXT,
        unavailable INTEGER NOT NULL DEFAULT 0,
        duplicate_of INTEGER REFERENCES tracks(id) ON DELETE SET NULL,
        play_count INTEGER NOT NULL DEFAULT 0,
        last_played_at REAL,
        added_at REAL NOT NULL,
        UNIQUE(folder_id, path)
    );

    CREATE INDEX tracks_album_order ON tracks(album_id, disc_no, track_no);
    CREATE INDEX tracks_folder_path ON tracks(folder_id, path);
    CREATE INDEX tracks_unavailable ON tracks(unavailable);

    CREATE TABLE playlists (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        created_at REAL NOT NULL,
        updated_at REAL NOT NULL,
        UNIQUE(name)
    );

    CREATE TABLE playlist_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
        track_id INTEGER NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
        position INTEGER NOT NULL
    );

    CREATE INDEX playlist_items_order ON playlist_items(playlist_id, position);

    CREATE TABLE scan_runs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        folder_id TEXT REFERENCES folders(id) ON DELETE SET NULL,
        started_at REAL NOT NULL,
        finished_at REAL,
        added INTEGER NOT NULL DEFAULT 0,
        updated INTEGER NOT NULL DEFAULT 0,
        missing INTEGER NOT NULL DEFAULT 0,
        failed INTEGER NOT NULL DEFAULT 0,
        cancelled INTEGER NOT NULL DEFAULT 0
    );

    CREATE TABLE settings (
        key TEXT PRIMARY KEY NOT NULL,
        value BLOB NOT NULL,
        updated_at REAL NOT NULL
    );

    CREATE VIRTUAL TABLE track_search USING fts5(
        title,
        artist,
        album,
        tokenize = 'unicode61 remove_diacritics 2'
    );

    CREATE TRIGGER tracks_search_insert AFTER INSERT ON tracks BEGIN
        INSERT INTO track_search(rowid, title, artist, album)
        SELECT new.id, new.title, ar.name, al.title
        FROM artists ar, albums al
        WHERE ar.id = new.artist_id AND al.id = new.album_id;
    END;

    CREATE TRIGGER tracks_search_delete AFTER DELETE ON tracks BEGIN
        DELETE FROM track_search WHERE rowid = old.id;
    END;

    CREATE TRIGGER tracks_search_update AFTER UPDATE OF title, artist_id, album_id ON tracks BEGIN
        DELETE FROM track_search WHERE rowid = old.id;
        INSERT INTO track_search(rowid, title, artist, album)
        SELECT new.id, new.title, ar.name, al.title
        FROM artists ar, albums al
        WHERE ar.id = new.artist_id AND al.id = new.album_id;
    END;

    CREATE TRIGGER albums_search_update AFTER UPDATE OF title ON albums BEGIN
        DELETE FROM track_search WHERE rowid IN (SELECT id FROM tracks WHERE album_id = old.id);
        INSERT INTO track_search(rowid, title, artist, album)
        SELECT t.id, t.title, ar.name, new.title
        FROM tracks t JOIN artists ar ON ar.id = t.artist_id
        WHERE t.album_id = new.id;
    END;

    CREATE TRIGGER artists_search_update AFTER UPDATE OF name ON artists BEGIN
        DELETE FROM track_search WHERE rowid IN (SELECT id FROM tracks WHERE artist_id = old.id);
        INSERT INTO track_search(rowid, title, artist, album)
        SELECT t.id, t.title, new.name, al.title
        FROM tracks t JOIN albums al ON al.id = t.album_id
        WHERE t.artist_id = new.id;
    END;
    """
}
