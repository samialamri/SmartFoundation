#!/usr/bin/env python3
"""Build a protected meter integration draft; does not connect to SQL Server.
Inputs: original 08.2A rehearsal file and organization MeterReadForOccubentAndExitSP.sql.
Usage: python build_meter_draft.py REHEARSAL.sql SOURCE.sql OUTPUT.sql
"""
import hashlib
import re
import sys
from pathlib import Path

REHEARSAL_SHA = "d33b53f37b81117d6cfb34913dd90e397a19606d19718e8e67f690bc7d6ccb7d"
BRANCH_SHA = "e5b6837ed206e1af29f291c884841f6945b900b34796f57abc0e85a0552ec1f1"
SOURCE_BLOB = "dc64a712fe1eb4d65feb66a905398f8f8b318d91"
ANCHOR = "        ----------------------------------------------------------------\n        -- Business validations => THROW 50001\n"

def main():
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    rehearsal, source, output = map(Path, sys.argv[1:])
    raw = rehearsal.read_bytes()
    if hashlib.sha256(raw).hexdigest() != REHEARSAL_SHA:
        raise SystemExit("REHEARSAL_SHA_MISMATCH")
    chunks = re.findall(r"SET @Branch=@Branch\+CONVERT\(NVARCHAR\(MAX\),0x([0-9A-Fa-f]+)\);", raw.decode("utf-8-sig"))
    branch_raw = b"".join(bytes.fromhex(x) for x in chunks)
    if len(chunks) != 14 or hashlib.sha256(branch_raw).hexdigest() != BRANCH_SHA:
        raise SystemExit("BRANCH_SHA_MISMATCH")
    branch = branch_raw.decode("utf-16le")
    src = source.read_bytes()
    if hashlib.sha1(("blob %d\0" % len(src)).encode("ascii") + src).hexdigest() != SOURCE_BLOB:
        raise SystemExit("SOURCE_BLOB_MISMATCH: obtain the exact organization file bytes")
    source_text = src.decode("utf-8-sig")
    newline = "\r\n" if "\r\n" in source_text else "\n"
    anchor = ANCHOR.replace("\n", newline)
    if source_text.count(anchor) != 1 or "N'SWAP_APPROVE'" in source_text or "N'SWAP'" in source_text:
        raise SystemExit("SOURCE_ANCHOR_MISMATCH")
    candidate = source_text.replace(anchor, branch + anchor, 1)
    if candidate.count("N'SWAP_APPROVE'") != 1 or candidate.count("N'SWAP'") != 1:
        raise SystemExit("UNEXPECTED_BRANCH_COUNT")
    # Never run generated source directly. Same-day tariff policy and final integration pending.
    output.write_text("-- DRAFT ONLY; no application or compilation authorized.\nTHROW 51000,N'مسودة قراءات التبديل؛ لا تنفذ منفردة.',1;\n/*\n" + candidate + "\n*/\n", encoding="utf-8-sig")
    print("EXTRACTION_PASS; DRAFT_CREATED:", output)

if __name__ == "__main__":
    main()
