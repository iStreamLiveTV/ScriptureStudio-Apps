#!/usr/bin/perl
# Scripture Studio Bridge — by David M · iStream Live (istreamlive.net)
# A tiny local web server so apps with their own built-in browser
# (Ecamm Live, Wirecast, mimoLive, Streamlabs …) can show Scripture Studio.
#   Panel:    http://localhost:7777/
#   Display:  http://localhost:7777/display
# Uses only Perl, which comes with macOS. Close this window to stop it.
use strict;
use warnings;
use IO::Socket::INET;
use File::Basename qw(dirname);
use Cwd qw(abs_path);
use File::Path qw(make_path);
use POSIX qw(strftime);

$| = 1;
my $dir  = dirname(abs_path($0));
my $port = $ENV{SS_PORT} || 7777;
my $server;
for my $p ($port .. $port + 20) {
    $server = IO::Socket::INET->new(LocalAddr => '127.0.0.1', LocalPort => $p, Listen => 64, ReuseAddr => 1, Proto => 'tcp');
    if ($server) { $port = $p; last; }
}
die "Could not start: ports $port-" . ($port + 20) . " are busy.\n" unless $server;

my $state = '';      # last STATE message from the panel (JSON text)
my $seq   = 0;       # bumps on every new state
my %seen;            # who => last poll time
# Songs are kept in a file so they survive browser resets and are shared by OBS, Chrome and Ecamm.
my $data_dir = ($^O eq 'darwin' ? "$ENV{HOME}/Library/Application Support/Scripture Studio" : ($ENV{HOME} // '.') . '/.scripture-studio');
make_path("$data_dir/backups");
my $songs_file = "$data_dir/songs.json";
my %types = (html => 'text/html; charset=utf-8', js => 'text/javascript', css => 'text/css', png => 'image/png',
             jpg => 'image/jpeg', jpeg => 'image/jpeg', svg => 'image/svg+xml', json => 'application/json', txt => 'text/plain; charset=utf-8');

print "\n  ✦ Scripture Studio Bridge is running\n";
print "  ─────────────────────────────────────────────\n";
print "  Control panel : http://localhost:$port/\n";
print "  Display URL   : http://localhost:$port/display\n";
print "  (paste the Display URL into Ecamm Live → Overlays → New Widget Overlay)\n\n";
print "  Songs are saved in: $songs_file\n";
print "  Keep this window open while you stream. Close it to stop.\n\n";
if (($ARGV[0] // '') eq '--open') {
    my $u = "http://localhost:$port/";
    my $chrome = (-d '/Applications/Google Chrome.app' || -d "$ENV{HOME}/Applications/Google Chrome.app") ? 'Google Chrome'
               : (-d '/Applications/Microsoft Edge.app') ? 'Microsoft Edge' : '';
    if ($chrome) { system("open -na '$chrome' --args --app='$u' --window-size=1400,860 >/dev/null 2>&1 &"); }
    else { system("open '$u' >/dev/null 2>&1 &"); }
}

while (1) {
    my $c = $server->accept or next;
    eval { handle($c); 1 };
    close $c;
}

sub reply {
    my ($c, $code, $type, $body, $extra) = @_;
    my %msg = (200 => 'OK', 204 => 'No Content', 404 => 'Not Found', 400 => 'Bad Request', 405 => 'Method Not Allowed');
    $body //= '';
    my $h = "HTTP/1.1 $code " . ($msg{$code} // 'OK') . "\r\n"
          . "Content-Type: $type\r\nContent-Length: " . length($body) . "\r\n"
          . "Cache-Control: no-store\r\nAccess-Control-Allow-Origin: *\r\nAccess-Control-Expose-Headers: X-Seq\r\n"
          . "Connection: close\r\n" . ($extra // '') . "\r\n";
    print $c $h . $body;
}

sub handle {
    my $c = shift;
    local $SIG{ALRM} = sub { die "timeout\n" };
    alarm 20;
    binmode $c;
    my $line = <$c>;
    unless (defined $line) { alarm 0; return; }
    $line =~ s/\r?\n$//;
    my ($method, $target) = split / /, $line;
    my %h;
    while (my $l = <$c>) { $l =~ s/\r?\n$//; last if $l eq ''; my ($k, $v) = split /:\s*/, $l, 2; $h{lc $k} = $v // ''; }
    my $body = '';
    if (my $len = $h{'content-length'}) { $len = 40_000_000 if $len > 40_000_000; my $got = 0; while ($got < $len) { my $r = read($c, my $buf, $len - $got); last unless $r; $body .= $buf; $got += $r; } }
    alarm 0;
    my ($path, $query) = split /\?/, ($target // '/'), 2;
    my %q = map { my ($k, $v) = split /=/, $_, 2; ($k => ($v // '')) } split /&/, ($query // '');

    if ($method eq 'OPTIONS') { return reply($c, 204, 'text/plain', '', "Access-Control-Allow-Methods: GET, POST, DELETE\r\nAccess-Control-Allow-Headers: Content-Type\r\n"); }

    if ($path eq '/api/state') {
        if ($method eq 'POST') { $state = $body; $seq++; return reply($c, 200, 'application/json', qq({"ok":true,"seq":$seq})); }
        my $who = $q{who} || 'display'; $who =~ s/[^\w-]//g; $seen{$who} = time;
        my $since = $q{since} // 0; $since = 0 unless $since =~ /^\d+$/;
        return reply($c, 204, 'text/plain', '') if !$state || $since >= $seq;
        return reply($c, 200, 'application/json; charset=utf-8', $state, "X-Seq: $seq\r\n");
    }
    if ($path eq '/api/songs') {
        if ($method eq 'POST') {
            return reply($c, 400, 'text/plain', 'Bad data') unless $body =~ /^\s*\{/ && $body =~ /"songs"/;
            my $day = strftime('%Y-%m-%d', localtime);
            if (-f $songs_file && !-f "$data_dir/backups/songs-$day.json") {
                if (open(my $in, '<:raw', $songs_file)) { local $/; my $old = <$in>; close $in;
                    if (open(my $bk, '>:raw', "$data_dir/backups/songs-$day.json")) { print $bk $old; close $bk; } }
                my @old; if (opendir(my $dh, "$data_dir/backups")) { @old = sort map { "$data_dir/backups/$_" } grep { /^songs-.*\.json$/ } readdir $dh; closedir $dh; } unlink @old[0 .. $#old - 30] if @old > 30;
            }
            open(my $out, '>:raw', "$songs_file.tmp") or return reply($c, 400, 'text/plain', 'Cannot save');
            print $out $body; close $out; rename "$songs_file.tmp", $songs_file;
            return reply($c, 200, 'application/json', '{"ok":true}');
        }
        my $data = '{"songs":[],"deleted":{}}';
        if (open(my $in, '<:raw', $songs_file)) { local $/; $data = <$in>; close $in; }
        return reply($c, 200, 'application/json; charset=utf-8', $data);
    }
    if ($path eq '/api/media') {
        # pictures shown by the panel — kept so OBS on another browser, vMix or Ecamm can load them
        my $id = $q{id} // ''; return reply($c, 400, 'text/plain', 'Bad id') unless $id =~ /^[\w-]{4,64}$/;
        mkdir "$data_dir/media" unless -d "$data_dir/media";
        if ($method eq 'POST') {
            return reply($c, 400, 'text/plain', 'Empty') unless length $body;
            my $ext = ($h{'content-type'} // '') =~ /png/ ? 'png' : ($h{'content-type'} // '') =~ /webp/ ? 'webp' : 'jpg';
            for my $e (qw(png jpg webp)) { unlink "$data_dir/media/$id.$e" if $e ne $ext; }
            open(my $out, '>:raw', "$data_dir/media/$id.$ext.tmp") or return reply($c, 400, 'text/plain', 'Cannot save');
            print $out $body; close $out; rename "$data_dir/media/$id.$ext.tmp", "$data_dir/media/$id.$ext";
            return reply($c, 200, 'application/json', '{"ok":true}');
        }
        if ($method eq 'DELETE' || ($q{delete} // '') eq '1') { unlink "$data_dir/media/$id.$_" for qw(png jpg webp); return reply($c, 200, 'application/json', '{"ok":true}'); }
        for my $e (qw(png jpg webp)) {
            my $f = "$data_dir/media/$id.$e"; next unless -f $f;
            open(my $in, '<:raw', $f) or last; local $/; my $data = <$in>; close $in;
            return reply($c, 200, $e eq 'png' ? 'image/png' : $e eq 'webp' ? 'image/webp' : 'image/jpeg', $method eq 'HEAD' ? '' : $data);
        }
        return reply($c, 404, 'text/plain', 'Not found');
    }
    if ($path eq '/api/status') {
        my $now = time;
        my $list = join ',', map { qq("$_":) . ($now - $seen{$_}) } sort keys %seen;
        return reply($c, 200, 'application/json', qq({"ok":true,"seq":$seq,"port":$port,"seen":{$list}}));
    }
    return reply($c, 405, 'text/plain', 'Method not allowed') unless $method eq 'GET' || $method eq 'HEAD';

    my $file = $path eq '/' || $path eq '/panel' ? 'Scripture-Studio.html'
             : $path eq '/display'               ? 'Scripture-Studio-Display.html'
             : $path;
    $file =~ s{^/+}{};
    $file =~ s/%([0-9A-Fa-f]{2})/chr(hex($1))/ge;
    return reply($c, 404, 'text/plain', 'Not found') if $file =~ m{\.\.|^/|\\} || $file eq '';
    my $full = "$dir/$file";
    return reply($c, 404, 'text/plain', 'Not found') unless -f $full;
    open(my $fh, '<:raw', $full) or return reply($c, 404, 'text/plain', 'Not found');
    local $/; my $data = <$fh>; close $fh;
    my ($ext) = $file =~ /\.(\w+)$/;
    reply($c, 200, $types{lc($ext // '')} // 'application/octet-stream', $method eq 'HEAD' ? '' : $data);
}
