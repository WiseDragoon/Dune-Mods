#!/usr/bin/env python3
"""Where the save keeps given items: every stack of the given template ids, by inventory, with the owning actor's
class, building type (placeables.building_type), base (owner_entity_id) and location. Read-only: works on a copy of
the save (game.db: 4-byte version, 4-byte size, zlib stream of an SQLite database; MODDING-NOTES "The save file").

    tools/save_items.py Silicone MelangeSpice T6Machinery      # the current save
    tools/save_items.py --db path/to/game.db Silicone          # another copy (a backup, autosave/N.bak)

Written 2026-12-03 to check that a stack taken from a far base by StorageSorter's build supply is saved on both
sides (the far chest's stack smaller, the near chest's new stack present, nothing doubled after a reload).
"""
import argparse, glob, os, sqlite3, struct, tempfile, zlib

# The save of the Steam account that played (its folder is named by the account's Steam ID).
SAVES = os.path.expanduser('~/Games/Steam/steamapps/compatdata/1172710/pfx/drive_c/users/steamuser/AppData/Local/'
                           'DuneSandbox/Saved/Cloud/PlayerClientStorage/FLS_retail/')
SAVE = next(iter(sorted(glob.glob(SAVES + '*/game.db'))), SAVES + '<steam id>/game.db')


def open_copy(path):
    raw = open(path, 'rb').read()
    _, size = struct.unpack('<II', raw[:8])
    db = zlib.decompress(raw[8:])
    if len(db) != size:
        raise SystemExit(f'{path}: size field {size}, decompressed {len(db)}')
    tmp = tempfile.NamedTemporaryFile(suffix='.sqlite', delete=False)
    tmp.write(db)
    tmp.close()
    return sqlite3.connect(f'file:{tmp.name}?mode=ro', uri=True), tmp.name


def columns(c, table):
    return {r[1] for r in c.execute(f'pragma table_info({table})')}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('templates', nargs='+')
    ap.add_argument('--db', default=SAVE)
    a = ap.parse_args()
    c, tmp = open_copy(a.db)
    try:
        acols = columns(c, 'actors')
        loc = [x for x in ('location_x', 'location_y', 'location_z') if x in acols]
        sel_loc = ', '.join('a.' + x for x in loc) if loc else 'NULL, NULL, NULL'
        q = f'''select i.template_id, i.stack_size, i.position_index, i.id, inv.id, inv.max_item_volume,
                       a.id, a.class, p.building_type, p.owner_entity_id, {sel_loc}
                from items i join inventories inv on inv.id = i.inventory_id
                left join actors a on a.id = inv.actor_id
                left join placeables p on p.id = a.id
                where i.template_id in ({','.join('?' * len(a.templates))})
                order by i.template_id, p.owner_entity_id, inv.id, i.position_index'''
        totals = {}
        for (t, n, slot, item, inv, maxvol, actor, cls, row, owner, *xyz) in c.execute(q, a.templates):
            where = (cls or '?').rsplit('.', 1)[-1]
            pos = ' at (%.0f, %.0f) m' % (xyz[0] / 100, xyz[1] / 100) if xyz and xyz[0] is not None else ''
            print(f'{t:24} {n:8d}  item {item:<9} slot {slot:<3} inventory {inv:<7} (max vol {maxvol}) {where} '
                  f'{row or ""} base {owner}{pos}')
            key = (t, owner)
            totals[key] = totals.get(key, 0) + n
        print('--- totals by base')
        for (t, owner), n in sorted(totals.items(), key=lambda kv: (kv[0][0], str(kv[0][1]))):
            print(f'{t:24} base {owner}: {n}')
    finally:
        c.close()
        os.unlink(tmp)


if __name__ == '__main__':
    main()
