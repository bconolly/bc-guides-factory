#!/usr/bin/env bash
set -euo pipefail
usage() { echo "usage: check-hidden-unicode.sh [file ...]   (no files: every file git tracks)" >&2; exit 2; }
case "${1:-}" in --from|-*) usage ;; esac
command -v perl >/dev/null || { echo "check-hidden-unicode: perl is required" >&2; exit 2; }
if [ "$#" -eq 0 ]; then
  git rev-parse --show-toplevel >/dev/null 2>&1 || { echo "check-hidden-unicode: not in a git repo and no files given" >&2; exit 2; }
  cd "$(git rev-parse --show-toplevel)"
  git ls-files -z | perl -0 -ne 'chomp; print "$_\0" if -f $_ && ! -l $_' > "${TMPDIR:-/tmp}/hidden-unicode-files.$$"
  trap 'rm -f "${TMPDIR:-/tmp}/hidden-unicode-files.$$"' EXIT
  set -- --from "${TMPDIR:-/tmp}/hidden-unicode-files.$$"
fi
exec perl -e '
use strict; use warnings; use Encode qw(decode FB_DEFAULT);
my @files;
if (@ARGV && $ARGV[0] eq "--from") { open my $l, "<", $ARGV[1] or die "cannot read list\n"; local $/ = "\0"; while (my $f = <$l>) { chomp $f; push @files, $f } }
else { @files = @ARGV }
my $always = qr/[\x{202A}-\x{202E}\x{2066}-\x{2069}\x{E0000}-\x{E007F}\x{E0100}-\x{E01EF}]/;
my $strict = qr/[\x{200B}-\x{200F}\x{2060}-\x{2064}\x{FEFF}\x{00AD}\x{180E}]/;
my %name = (0x200B=>"ZERO WIDTH SPACE",0x200C=>"ZERO WIDTH NON-JOINER",0x200D=>"ZERO WIDTH JOINER",0x200E=>"LEFT-TO-RIGHT MARK",0x200F=>"RIGHT-TO-LEFT MARK",0x202A=>"LRE",0x202B=>"RLE",0x202C=>"PDF",0x202D=>"LRO",0x202E=>"RLO",0x2060=>"WORD JOINER",0x2066=>"LRI",0x2067=>"RLI",0x2068=>"FSI",0x2069=>"PDI",0xFEFF=>"ZERO WIDTH NO-BREAK SPACE",0x00AD=>"SOFT HYPHEN",0x180E=>"MONGOLIAN VOWEL SEPARATOR",0x000D=>"LONE CARRIAGE RETURN",0x0085=>"NEXT LINE",0x2028=>"LINE SEPARATOR",0x2029=>"PARAGRAPH SEPARATOR");
sub label { my $c = shift; return $name{$c} // ($c >= 0xE0000 && $c <= 0xE007F ? "TAG CHARACTER" : $c >= 0xE0100 ? "VARIATION SELECTOR SUPPLEMENT" : $c >= 0x2061 && $c <= 0x2064 ? "INVISIBLE OPERATOR" : "INVISIBLE") }
my $line_breaks = qr/\r(?!\n)|[\x{0085}\x{2028}\x{2029}]/;
my $well_formed_utf8 = qr/[\xC2-\xDF][\x80-\xBF]|\xE0[\xA0-\xBF][\x80-\xBF]|[\xE1-\xEC\xEE\xEF][\x80-\xBF]{2}|\xED[\x80-\x9F][\x80-\xBF]|\xF0[\x90-\xBF][\x80-\xBF]{2}|[\xF1-\xF3][\x80-\xBF]{3}|\xF4[\x80-\x8F][\x80-\xBF]{2}/;
sub replace_stray_bytes { my $s = shift; $s =~ s{($well_formed_utf8)|[\x80-\xFF]}{$1 // "\xEF\xBF\xBD"}ge; return $s }
sub is_pdf { my $f = shift; return 0 unless $f =~ /\.pdf\z/i; open my $h, "<:raw", $f or return 0; read $h, my $head, 5; return ($head // "") eq "%PDF-" }
sub in_ci_or_agent_dir { my $f = shift; return $f =~ m{(^|/)\.(claude|github)/} }
sub is_strict { my $f = shift; return $f =~ m{(^|/)(CLAUDE(\.local)?\.md|AGENTS\.md|\.mcp\.json|\.cursorrules)$}i || in_ci_or_agent_dir($f) || $f =~ m{(^|/)\.cursor/} || $f =~ m{(^|/)docs/plan/} || $f =~ m{\.(md|mdc|txt)$}i }
my ($found, $bad) = (0, 0);
for my $f (@files) {
  if (-l $f) { print STDERR "check-hidden-unicode: skipping $f (symbolic link)\n"; next }
  if (! -f $f) { print STDERR "check-hidden-unicode: $f is not a regular file\n"; $bad = 1; next }
  my $strict_file = is_strict($f);
  my $binary = -s $f && -B $f;
  next if !$strict_file && $binary;
  my $check_breaks = in_ci_or_agent_dir($f) && (!$binary || $f =~ /\.ya?ml$/i) && !is_pdf($f);
  my $hidden = $check_breaks ? qr/$always|$strict|$line_breaks/ : qr/$always|$strict/;
  open my $h, "<:raw", $f or do { print STDERR "check-hidden-unicode: cannot read $f\n"; $bad = 1; next };
  my $n = 0;
  while (my $raw = <$h>) {
    $n++;
    my $line = decode("UTF-8", $check_breaks ? replace_stray_bytes($raw) : $raw, FB_DEFAULT);
    $line =~ s/^\x{FEFF}// if $n == 1;
    while ($line =~ /($hidden)/g) {
      my $c = ord $1;
      next if !$strict_file && chr($c) !~ $always;
      printf "%s:%d:%d: U+%04X %s\n", $f, $n, pos($line), $c, label($c);
      $found++;
    }
  }
  close $h;
}
if ($found) { print STDERR "check-hidden-unicode: $found hidden, bidi or line break character(s) found. Remove them, or see docs/security-checks.md if one is intended.\n"; exit 1 }
exit($bad ? 2 : 0);
' -- "$@"
