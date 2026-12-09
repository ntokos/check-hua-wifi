# Changelog

All notable changes to `check_hua_wifi` will be documented in this file.

## [1.0] - 2026-12-09

### Added
- Initial release of `check_hua_wifi.pl` for Icinga 2 and Nagios.
- SNMP table walk of `HUAWEI-WLAN-GLOBAL-MIB::hwWlanApGpStatEntry` (`1.3.6.1.4.1.2011.6.139.12.1.9.1`) supporting 2.4 GHz (`.2`), 5 GHz (`.3`), and 6 GHz (`.4`) client counters.
- Support for SNMPv1 (`-1`), SNMPv2c (default), and SNMPv3 (`-l`, `-x`, `-a`, `-X`, `-L`).
- Controller-wide warning (`-w`) and critical (`-c`) thresholds on total registered clients.
- Band selection filter (`-b` / `--bands`) accepting comma-separated `2g`, `5g`, and `6g` values.
- Summary vs. full reporting mode (`-f` / `--full`, default `false`) to toggle per-band counts in status text and performance data.
- Per-AP-group performance data with filtering options: `-d` / `--skip-default`, `-g` / `--group`, and `-z` / `--hide-empty`.