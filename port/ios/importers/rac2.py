# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 the OpenRAC contributors
"""Prepare a user-selected Going Commando disc with the existing exporter, entirely on the device.

The same steps as the desktop launcher's "Unpack the disc's files" (tools/extractor.py --game rac2)
and "Get the levels ready" (extractor/extract.py port), run one level at a time in this process:
iOS starts no worker processes."""
import hashlib
import json
from pathlib import Path

import wads
from disc import Disc, SECTOR
from openrac_common import disc_files, iso9660
from extract import export_port_wad_level, export_port_wad_flight, levels_stamp_name, share_identical_files
from port import levels_format


def prepare(data_folder, progress, engine):
    data = Path(data_folder)
    iso = data / f"iso_data/{engine['game']}/disc.iso"
    progress("Checking your disc…")
    with Disc(iso) as disc:
        version = wads.identify(disc)
        if version is None or version.game != "rac2" or version.key != engine["version"]:
            raise ValueError(f"This build of OpenRAC plays Going Commando {engine['serial']} "
                             f"({engine['version']}); this disc is another game or release.")
        source = wads.WadDisc(disc, version)
        entry = next((e for e in iso9660.files(iso) if e[0] == engine["bootFile"]), None)
        if entry is None:
            raise ValueError(f"The disc has no {engine['bootFile']}")
        boot = disc.read(entry[1] * SECTOR, entry[2])
        if hashlib.sha1(boot).hexdigest() != engine["bootSha1"]:
            raise ValueError("The disc executable does not match the selected catalogue version")
        (iso.parent / engine["bootFile"]).write_bytes(boot)
        (iso.parent / "buildinfo.json").write_text(json.dumps([{
            "serial": engine["serial"], "version": engine["key"], "elf_sha1": version.executable_sha1,
            "image": "disc.iso",
        }]) + "\n")
        survey = source.survey()
        numbers = [level["id"] for level in survey["levels"] if "ranges" in level]
        flights = version.flight_count
    # The disc's files and their sector map: the game reads these, never the image.
    progress("Writing the disc's files…")
    disc_files.write_disc(iso, iso.parent, engine["game"], engine["bootFile"], log=lambda _: None)
    levels = data / engine["levels"]
    levels.mkdir(parents=True, exist_ok=True)
    total = len(numbers) + flights
    for step, number in enumerate(numbers, 1):
        progress(f"Preparing levels: {step} / {total}")
        export_port_wad_level(iso, number, levels, 0)
    for flight in range(flights):
        progress(f"Preparing ship flights: {len(numbers) + flight + 1} / {total}")
        export_port_wad_flight(iso, flight, levels, 0)
    progress("Sharing files the levels have alike…")
    share_identical_files(levels)
    (levels / levels_stamp_name("rac2")).write_text(json.dumps({"format": levels_format("rac2")}) + "\n")
    progress("Your game is ready.")
