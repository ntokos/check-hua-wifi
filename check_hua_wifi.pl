#!/usr/bin/env perl
#
####################### check_hua_wifi ###################
# Version : 1.0
# Date    : Dec 09 2026
# Author  : Christos Ntokos (University of Ioannina)
# Help    : https://github.com/ntokos
# Licence : GPL - http://www.fsf.org/licenses/gpl.txt
#
# ============================== VERSIONS ====================================
# v1.0: Dec 09 2026
#      - Initial version
#
# Description :
#   Icinga2 / Nagios plugin to check Huawei WLAN Access Controller
#   associated station statistics (controller totals, 2.4GHz / 5GHz / 6GHz
#   band totals, and per-AP-group counts) via SNMP using
#   HUAWEI-WLAN-GLOBAL-MIB::hwWlanApGpStatEntry
#   (1.3.6.1.4.1.2011.6.139.12.1.9.1).
#################################################################
#
# Help : ./check_hua_wifi.pl -h
#

use strict;
use warnings;
use Net::SNMP;
use Getopt::Long;

my $VERSION = '1.0';

my %ERRORS = (
    'OK'       => 0,
    'WARNING'  => 1,
    'CRITICAL' => 2,
    'UNKNOWN'  => 3,
);

# HUAWEI-WLAN-GLOBAL-MIB::hwWlanApGpStatEntry
#   .2.<idx> = hwWlanApGpStatCurAssoc2gStaNum
#   .3.<idx> = hwWlanApGpStatCurAssoc5gStaNum
#   .4.<idx> = hwWlanApGpStatCurAssoc6gStaNum
my $OID_APGP_STAT_ENTRY = '1.3.6.1.4.1.2011.6.139.12.1.9.1';

# CLI Options
my $o_host         = undef;
my $o_port         = 161;
my $o_community    = 'public';
my $o_version      = '2c';
my $o_login        = undef;
my $o_passwd       = undef;
my $o_authproto    = 'sha';
my $o_privpass     = undef;
my $o_privproto    = 'aes';
my $o_timeout      = 10;
my $o_warn         = undef;
my $o_crit         = undef;
my $o_bands        = undef;
my $o_full         = 0;
my $o_group_regex  = undef;
my $o_skip_default = 0;
my $o_hide_empty   = 0;
my $o_verbose      = 0;
my $o_help         = 0;
my $o_version_opt  = 0;

sub print_usage {
    print << "EOF";
Usage: $0 -H <host> [-C <community> | -l <login> -x <passwd>] [options]

Options:
  -H, --hostname=STRING    Huawei AC hostname or IP address (required)
  -p, --port=INTEGER       SNMP port (default: 161)
  -C, --community=STRING   SNMPv1/v2c community string (default: public)
  -1, --v1                 Use SNMPv1 (default: SNMPv2c)
  -l, --login=STRING       SNMPv3 username
  -x, --passwd=STRING      SNMPv3 auth password
  -a, --authproto=STRING   SNMPv3 auth protocol: md5|sha (default: sha)
  -X, --privpass=STRING    SNMPv3 privacy password
  -L, --privproto=STRING   SNMPv3 privacy protocol: des|aes (default: aes)
  -t, --timeout=INTEGER    SNMP timeout in seconds (default: 10)
  -w, --warning=INTEGER    Warning threshold for total registered clients
  -c, --critical=INTEGER   Critical threshold for total registered clients
  -b, --bands=LIST         Comma-separated bands to report: 2g,5g,6g (default: all active bands)
  -f, --full               Include separate station counts per band in output and perfdata (default: false)
  -g, --group=REGEX        Filter AP groups in perfdata by regex (controller totals include all groups)
  -d, --skip-default       Exclude the 'default' AP group from per-group perfdata
  -z, --hide-empty         Omit AP groups with 0 associated stations from per-group perfdata
  -v, --verbose            Enable debug output
  -V, --version            Print plugin version
  -h, --help               Print this help message
EOF
}

sub verb {
    my ($msg) = @_;
    print "[DEBUG] $msg\n" if $o_verbose;
}

# Decode SNMP OCTET STRING index (<len>.<ascii1>.<ascii2>...) into hwWlanApGpStatAPGroupName
sub decode_ap_group_index {
    my ($idx_str) = @_;
    my @parts = split(/\./, $idx_str);
    return $idx_str unless @parts;

    my @chars;
    if (@parts > 1 && $parts[0] == (scalar(@parts) - 1)) {
        # Standard variable-length OCTET STRING index (leading length sub-identifier)
        @chars = @parts[1 .. $#parts];
    } else {
        # Fallback for IMPLIED OCTET STRING index
        @chars = @parts;
    }

    my $name = join('', map { chr($_) } @chars);
    $name =~ s/\0+$//;
    return length($name) ? $name : $idx_str;
}

Getopt::Long::Configure('bundling');
GetOptions(
    'H|hostname=s'   => \$o_host,
    'p|port=i'       => \$o_port,
    'C|community=s'  => \$o_community,
    '1|v1'           => sub { $o_version = '1' },
    'l|login=s'      => \$o_login,
    'x|passwd=s'     => \$o_passwd,
    'a|authproto=s'  => \$o_authproto,
    'X|privpass=s'   => \$o_privpass,
    'L|privproto=s'  => \$o_privproto,
    't|timeout=i'    => \$o_timeout,
    'w|warning=i'    => \$o_warn,
    'c|critical=i'   => \$o_crit,
    'b|bands=s'      => \$o_bands,
    'f|full'         => \$o_full,
    'g|group=s'      => \$o_group_regex,
    'd|skip-default' => \$o_skip_default,
    'z|hide-empty'   => \$o_hide_empty,
    'v|verbose'      => \$o_verbose,
    'V|version'      => \$o_version_opt,
    'h|help'         => \$o_help,
) or do { print_usage(); exit $ERRORS{'UNKNOWN'}; };

if ($o_help) {
    print_usage();
    exit $ERRORS{'OK'};
}
if ($o_version_opt) {
    print "check_hua_wifi version : $VERSION\n";
    exit $ERRORS{'OK'};
}
if (!defined($o_host)) {
    print "UNKNOWN: Missing required -H/--hostname argument.\n";
    print_usage();
    exit $ERRORS{'UNKNOWN'};
}
if (defined($o_warn) && defined($o_crit) && $o_warn > $o_crit) {
    print "UNKNOWN: Warning threshold ($o_warn) cannot be greater than critical ($o_crit).\n";
    exit $ERRORS{'UNKNOWN'};
}

# Validate -b/--bands if provided
my %requested_bands;
if (defined($o_bands)) {
    my @tokens = grep { length($_) } map { lc($_) =~ s/^\s+|\s+$//gr } split(/,/, $o_bands);
    if (!@tokens) {
        print "UNKNOWN: Empty value for -b/--bands (allowed: 2g, 5g, 6g).\n";
        exit $ERRORS{'UNKNOWN'};
    }
    foreach my $b (@tokens) {
        if ($b ne '2g' && $b ne '5g' && $b ne '6g') {
            print "UNKNOWN: Invalid band '$b' in -b/--bands (allowed: 2g, 5g, 6g).\n";
            exit $ERRORS{'UNKNOWN'};
        }
        $requested_bands{$b} = 1;
    }
}

# ---------------------------------------------------------------------------
# Establish SNMP Session
# ---------------------------------------------------------------------------
my ($session, $error);

if (defined($o_login)) {
    verb("Connecting to $o_host via SNMPv3 as $o_login");
    my %v3_args = (
        -hostname => $o_host,
        -port     => $o_port,
        -version  => 'snmpv3',
        -username => $o_login,
        -timeout  => $o_timeout,
    );
    if (defined($o_passwd)) {
        $v3_args{-authpassword} = $o_passwd;
        $v3_args{-authprotocol} = $o_authproto;
    }
    if (defined($o_privpass)) {
        $v3_args{-privpassword} = $o_privpass;
        $v3_args{-privprotocol} = $o_privproto;
    }
    ($session, $error) = Net::SNMP->session(%v3_args);
} else {
    verb("Connecting to $o_host via SNMPv$o_version");
    ($session, $error) = Net::SNMP->session(
        -hostname  => $o_host,
        -port      => $o_port,
        -version   => $o_version,
        -community => $o_community,
        -timeout   => $o_timeout,
    );
}

if (!defined($session)) {
    print "UNKNOWN: SNMP session error: $error\n";
    exit $ERRORS{'UNKNOWN'};
}

# ---------------------------------------------------------------------------
# Walk hwWlanApGpStatEntry (1.3.6.1.4.1.2011.6.139.12.1.9.1)
# ---------------------------------------------------------------------------
verb("Walking hwWlanApGpStatEntry ($OID_APGP_STAT_ENTRY)");

my %table_args = ( -baseoid => $OID_APGP_STAT_ENTRY );
$table_args{-maxrepetitions} = 25 if $o_version ne '1';

my $table    = $session->get_table(%table_args);
my $snmp_err = $session->error();
$session->close();

my %raw_rows;
my $has_6g = 0;

if (!defined($table)) {
    if ($snmp_err =~ /empty/i) {
        verb("Table returned empty (0 associated stations).");
    } else {
        print "UNKNOWN: SNMP walk on $OID_APGP_STAT_ENTRY failed: $snmp_err\n";
        exit $ERRORS{'UNKNOWN'};
    }
} else {
    foreach my $oid (keys %{$table}) {
        next unless $oid =~ /^\Q$OID_APGP_STAT_ENTRY\E\.(\d+)\.(.+)$/;
        my ($col, $idx) = ($1, $2);
        my $val = $table->{$oid};

        next unless defined($val) && $val =~ /^\d+$/;
        verb("OID=$oid col=$col idx=$idx val=$val");

        if ($col == 2) {
            # hwWlanApGpStatCurAssoc2gStaNum
            $raw_rows{$idx}{sta_2g} = int($val);
        } elsif ($col == 3) {
            # hwWlanApGpStatCurAssoc5gStaNum
            $raw_rows{$idx}{sta_5g} = int($val);
        } elsif ($col == 4) {
            # hwWlanApGpStatCurAssoc6gStaNum
            $raw_rows{$idx}{sta_6g} = int($val);
            $has_6g = 1;
        }
    }
}

# Determine active bands in canonical order
my @active_bands;
if (defined($o_bands)) {
    @active_bands = grep { $requested_bands{$_} } ('2g', '5g', '6g');
} else {
    @active_bands = ('2g', '5g');
    push @active_bands, '6g' if $has_6g;
}

# ---------------------------------------------------------------------------
# Calculate Per-AP-Group & Controller Totals
# ---------------------------------------------------------------------------
my $ctrl_total = 0;
my %ctrl_band  = ( '2g' => 0, '5g' => 0, '6g' => 0 );
my %ap_groups;

foreach my $idx (keys %raw_rows) {
    my $row  = $raw_rows{$idx};
    my $name = decode_ap_group_index($idx);

    my %g_band = (
        '2g' => $row->{sta_2g} // 0,
        '5g' => $row->{sta_5g} // 0,
        '6g' => $row->{sta_6g} // 0,
    );

    my $g_total = 0;
    foreach my $b (@active_bands) {
        $g_total       += $g_band{$b};
        $ctrl_band{$b} += $g_band{$b};
    }
    $ctrl_total += $g_total;

    $ap_groups{$name} = {
        total => $g_total,
        band  => \%g_band,
    };
}

# ---------------------------------------------------------------------------
# Evaluate Thresholds & Format Output + Performance Data
# ---------------------------------------------------------------------------
my $status = 'OK';
if (defined($o_crit) && $ctrl_total >= $o_crit) {
    $status = 'CRITICAL';
} elsif (defined($o_warn) && $ctrl_total >= $o_warn) {
    $status = 'WARNING';
}

my $warn_str = defined($o_warn) ? $o_warn : '';
my $crit_str = defined($o_crit) ? $o_crit : '';

my @perfdata = (
    "registered_clients=${ctrl_total};${warn_str};${crit_str};0",
);
if ($o_full) {
    foreach my $b (@active_bands) {
        push @perfdata, "clients_${b}=$ctrl_band{$b};;;0";
    }
}

foreach my $name (sort { lc($a) cmp lc($b) } keys %ap_groups) {
    next if $o_skip_default && $name eq 'default';
    next if defined($o_group_regex) && $name !~ /$o_group_regex/;

    my $g = $ap_groups{$name};
    next if $o_hide_empty && $g->{total} == 0;

    (my $safe_name = $name) =~ s/'/_/g;
    push @perfdata, "'clients_${safe_name}_total'=$g->{total};;;0";
    if ($o_full) {
        foreach my $b (@active_bands) {
            push @perfdata, "'clients_${safe_name}_${b}'=$g->{band}{$b};;;0";
        }
    }
}

my %band_labels = (
    '2g' => '2.4G',
    '5g' => '5G',
    '6g' => '6G',
);

my $band_text = '';
if ($o_full && @active_bands) {
    my @parts = map { "$band_labels{$_}: $ctrl_band{$_}" } @active_bands;
    $band_text = ' (' . join(', ', @parts) . ')';
}

printf "%s - Registered clients: %d%s | %s\n",
    $status, $ctrl_total, $band_text, join(' ', @perfdata);

exit $ERRORS{$status};

