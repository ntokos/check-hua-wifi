# check_hua_wifi

Icinga 2 / Nagios monitoring plugin written in Perl to check associated wireless client statistics on Huawei WLAN Access Controllers (AC) via SNMP.

It walks `HUAWEI-WLAN-GLOBAL-MIB::hwWlanApGpStatEntry` (`1.3.6.1.4.1.2011.6.139.12.1.9.1`) to report controller-wide client totals, per-band totals (2.4 GHz, 5 GHz, 6 GHz), and per-AP-group performance data.

## Features

- **SNMPv1, SNMPv2c, and SNMPv3** support (with MD5/SHA authentication and DES/AES privacy).
- **Controller-wide thresholds** (`-w` / `-c`) on total registered clients.
- **Per-AP-group performance data** automatically decoded from SNMP table indices, with options to exclude the `default` group (`-d`), hide empty groups (`-z`), or filter by regex (`-g`).
- **Band selection** (`-b 2g,5g,6g`) and **summary vs. full mode** (`-f`) to control whether per-band metrics are included in output and performance data.

## Requirements

- Perl 5
- `Net::SNMP`
- `Getopt::Long` (included in Perl core)

Install `Net::SNMP` on Debian/Ubuntu:

```bash
sudo apt-get install libnet-snmp-perl
```

Install `Net::SNMP` on RHEL/Rocky/AlmaLinux:

```bash
sudo dnf install perl-Net-SNMP
```

## Installation

Copy `check_hua_wifi.pl` to your Icinga 2 / Nagios plugin directory and make it executable:

```bash
sudo cp check_hua_wifi.pl /usr/lib/nagios/plugins/check_hua_wifi.pl
sudo chmod +x /usr/lib/nagios/plugins/check_hua_wifi.pl
```

## Usage

```text
Usage: ./check_hua_wifi.pl -H <host> [-C <community> | -l <login> -x <passwd>] [options]
```

### Options

| Option | Long Option | Description | Default |
| :--- | :--- | :--- | :--- |
| `-H` | `--hostname=STRING` | Huawei AC hostname or IP address (**required**) | — |
| `-p` | `--port=INTEGER` | SNMP UDP port | `161` |
| `-C` | `--community=STRING` | SNMPv1/v2c community string | `public` |
| `-1` | `--v1` | Use SNMPv1 instead of SNMPv2c | `2c` |
| `-l` | `--login=STRING` | SNMPv3 username | — |
| `-x` | `--passwd=STRING` | SNMPv3 authentication password | — |
| `-a` | `--authproto=STRING` | SNMPv3 authentication protocol (`md5` or `sha`) | `sha` |
| `-X` | `--privpass=STRING` | SNMPv3 privacy password | — |
| `-L` | `--privproto=STRING` | SNMPv3 privacy protocol (`des` or `aes`) | `aes` |
| `-t` | `--timeout=INTEGER` | SNMP timeout in seconds | `10` |
| `-w` | `--warning=INTEGER` | Warning threshold for total registered clients | — |
| `-c` | `--critical=INTEGER` | Critical threshold for total registered clients | — |
| `-b` | `--bands=LIST` | Comma-separated bands to report (`2g`, `5g`, `6g`) | all active bands |
| `-f` | `--full` | Include per-band counts in status output and perfdata | `false` |
| `-g` | `--group=REGEX` | Filter AP groups in perfdata by regex (totals include all groups) | — |
| `-d` | `--skip-default` | Exclude the `default` AP group from per-group perfdata | `false` |
| `-z` | `--hide-empty` | Omit AP groups with `0` clients from per-group perfdata | `false` |
| `-v` | `--verbose` | Enable debug output | `false` |
| `-V` | `--version` | Print plugin version | — |
| `-h` | `--help` | Print help message | — |

## Examples

### Default Mode (Totals Only)

```bash
./check_hua_wifi.pl -H 192.0.2.10 -C public -b 2g,5g -d -w 500 -c 800
```

Output:

```text
OK - Registered clients: 245 | registerd_clients=245;500;800;0 'clients_Building-A_total'=95;;;0 'clients_Building-B_total'=82;;;0 'clients_Lobby_total'=40;;;0 'clients_Office_total'=28;;;0
```

### Full Mode (`--full`)

Includes per-band counts in the status line and emits `clients_2g` / `clients_5g` / `clients_6g` and `'clients_<groupname>_2g'` / `5g` / `6g` metrics in performance data:

```bash
./check_hua_wifi.pl -H 192.0.2.10 -C public -b 2g,5g -d -f
```

Output:

```text
OK - Registered clients: 245 (2.4G: 65, 5G: 180) | registerd_clients=245;;;0 clients_2g=65;;;0 clients_5g=180;;;0 'clients_Building-A_total'=95;;;0 'clients_Building-A_2g'=25;;;0 'clients_Building-A_5g'=70;;;0 'clients_Building-B_total'=82;;;0 'clients_Building-B_2g'=22;;;0 'clients_Building-B_5g'=60;;;0 'clients_Lobby_total'=40;;;0 'clients_Lobby_2g'=10;;;0 'clients_Lobby_5g'=30;;;0 'clients_Office_total'=28;;;0 'clients_Office_2g'=8;;;0 'clients_Office_5g'=20;;;0
```

### SNMPv3 Example

```bash
./check_hua_wifi.pl -H 192.0.2.10 -l icinga_snmp -x AuthPass123 -a sha -X PrivPass123 -L aes -b 2g,5g -d -f
```

## Icinga 2 Configuration

### `CheckCommand` Definition

Add to `/etc/icinga2/conf.d/commands.conf`:

```icinga2
object CheckCommand "hua_wifi" {
  command = [ PluginDir + "/check_hua_wifi.pl" ]

  arguments = {
    "-H" = {
      value = "$hua_wifi_address$"
      required = true
    }
    "-p" = "$hua_wifi_port$"
    "-C" = "$hua_wifi_community$"
    "-1" = {
      set_if = "$hua_wifi_v1$"
    }
    "-l" = "$hua_wifi_v3_login$"
    "-x" = "$hua_wifi_v3_passwd$"
    "-a" = "$hua_wifi_v3_authproto$"
    "-X" = "$hua_wifi_v3_privpass$"
    "-L" = "$hua_wifi_v3_privproto$"
    "-t" = "$hua_wifi_timeout$"
    "-w" = "$hua_wifi_warn$"
    "-c" = "$hua_wifi_crit$"
    "-b" = "$hua_wifi_bands$"
    "-f" = {
      set_if = "$hua_wifi_full$"
    }
    "-g" = "$hua_wifi_group_regex$"
    "-d" = {
      set_if = "$hua_wifi_skip_default$"
    }
    "-z" = {
      set_if = "$hua_wifi_hide_empty$"
    }
  }

  vars.hua_wifi_address = "$address$"
}
```

### Example `Service` Definition

```icinga2
apply Service "wifi-clients" {
  import "generic-service"

  check_command = "hua_wifi"

  vars.hua_wifi_community = "public"
  vars.hua_wifi_bands = "2g,5g"
  vars.hua_wifi_skip_default = true
  vars.hua_wifi_full = true
  vars.hua_wifi_warn = 800
  vars.hua_wifi_crit = 1000

  assign where host.vars.device_type == "huawei_ac"
}
```

## MIB Reference

The plugin queries `HUAWEI-WLAN-GLOBAL-MIB::hwWlanApGpStatEntry` (`1.3.6.1.4.1.2011.6.139.12.1.9.1`), indexed by `hwWlanApGpStatAPGroupName`:

| OID | MIB Object | Description |
| :--- | :--- | :--- |
| `1.3.6.1.4.1.2011.6.139.12.1.9.1.2` | `hwWlanApGpStatCurAssoc2gStaNum` | Current associated 2.4 GHz stations per AP group |
| `1.3.6.1.4.1.2011.6.139.12.1.9.1.3` | `hwWlanApGpStatCurAssoc5gStaNum` | Current associated 5 GHz stations per AP group |
| `1.3.6.1.4.1.2011.6.139.12.1.9.1.4` | `hwWlanApGpStatCurAssoc6gStaNum` | Current associated 6 GHz stations per AP group |

## License

This project is licensed under the GNU General Public License (GPL) — see [http://www.fsf.org/licenses/gpl.txt](http://www.fsf.org/licenses/gpl.txt).