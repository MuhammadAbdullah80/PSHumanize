# PSHumanize

Byte sizes, durations, ordinals and plurals rendered for people to read.

Numbers that are correct but unreadable are a reporting bug. These are the
conversions every script ends up reimplementing, usually with the edge cases
wrong.

Works on Windows PowerShell 5.1 and PowerShell 7+, on Windows, Linux and macOS.
No dependencies.

```powershell
Import-Module ./PSHumanize/PSHumanize.psd1

Format-ByteSize 1536            # 1.5 KiB
Format-ByteSize 1500 -Decimal   # 1.5 kB
Format-Duration 7530            # 2h 5m
Format-Ordinal 21               # 21st
Format-Plural 3 'entry'         # 3 entries
Format-RelativeTime $stamp      # 3 hours ago
```

## Format-ByteSize

Steps up to the largest unit that keeps the number readable.

```powershell
Format-ByteSize 512                 # 512 B
Format-ByteSize 1024                # 1.0 KiB
Format-ByteSize 1023.6              # 1.0 KiB
Format-ByteSize 1536 -Decimals 3    # 1.500 KiB
Format-ByteSize -2048               # -2.0 KiB
```

Binary units (`KiB`, powers of 1024) by default; `-Decimal` switches to SI
(`kB`, powers of 1000), because disk vendors count one way and filesystems the
other and the caller has to say which they mean.

Two details worth naming:

- **Whole bytes carry no decimals.** `512 B`, not `512.0 B`.
- **Rounding can promote a unit.** 1023.6 B rounds to 1024 B, which is a whole
  KiB, so it prints `1.0 KiB` rather than the self-contradictory `1024 B`.

Output uses the invariant culture. A report that says `1,5 GiB` on one machine
and `1.5 GiB` on another is not comparable.

## Format-Duration

```powershell
Format-Duration 0.12            # 120ms
Format-Duration 45              # 45s
Format-Duration 125             # 2m 5s
Format-Duration 7530            # 2h 5m
Format-Duration 7530 -Parts 3   # 2h 5m 30s
Format-Duration 86460           # 1d 1m
```

`-Parts` (default 2) caps how many units are kept — enough to be useful, short
enough for a table cell. Empty units are skipped rather than padded, so
`86460` seconds is `1d 1m` and not `1d 0h`. Below one second the answer is in
milliseconds, since seconds are the wrong unit there.

## Format-Ordinal

```powershell
Format-Ordinal 1     # 1st
Format-Ordinal 11    # 11th
Format-Ordinal 21    # 21st
Format-Ordinal 111   # 111th
```

The teens are the trap: 11, 12 and 13 take `-th` despite ending in 1, 2 and 3,
and that repeats at every hundred.

## Format-Plural

```powershell
Format-Plural 1 'file'              # 1 file
Format-Plural 0 'file'              # 0 files
Format-Plural 3 'entry'             # 3 entries
Format-Plural 2 'person' 'people'   # 2 people
Format-Plural 3 'file' -NoCount     # files
```

Only a count of exactly one takes the singular — zero and negatives take the
plural. The plural is guessed by `Get-PluralForm`, which handles the regular
cases (consonant + y to -ies, sibilants to -es, otherwise -s). Irregular nouns
should be passed explicitly rather than guessed at.

## Format-RelativeTime

```powershell
Format-RelativeTime $stamp                       # 3 hours ago
Format-RelativeTime $stamp -Reference $baseline  # deterministic
Format-RelativeTime $future                      # in 10 minutes
```

Boundaries are deliberately fuzzy — 68 minutes reads better as `an hour ago`
than 61 minutes would as `1 hour ago`. Anything under 45 seconds is `just now`,
in either direction. Pass `-Reference` for a deterministic result; it defaults
to `[datetime]::UtcNow`.

## Tests

```powershell
./tests/run.ps1
```

79 checks, no test framework dependency. CI runs them on PowerShell Core across
Linux and Windows, and again on Windows PowerShell 5.1.

## License

MIT
