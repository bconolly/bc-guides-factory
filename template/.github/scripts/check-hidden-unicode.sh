#!/usr/bin/env bash
set -euo pipefail
usage() { echo "usage: check-hidden-unicode.sh [file ...] | -- [file ...]   (no arguments: every file git tracks)" >&2; exit 2; }
# After -- every name is a file, even one that starts with a dash, and no names means nothing to check.
files_given=
case "${1:-}" in --) files_given=1; shift ;; -*) usage ;; esac
command -v perl >/dev/null || { echo "check-hidden-unicode: perl is required" >&2; exit 2; }
list=
if [ -z "$files_given" ] && [ "$#" -eq 0 ]; then
  git rev-parse --show-toplevel >/dev/null 2>&1 || { echo "check-hidden-unicode: not in a git repo and no files given" >&2; exit 2; }
  cd "$(git rev-parse --show-toplevel)"
  list=$(mktemp)
  trap 'rm -f "$list"' EXIT
  git ls-files -z | perl -0 -ne 'chomp; print "$_\0" if -f $_ && ! -l $_' > "$list"
fi
# Not exec, so that the trap still runs.
perl -e '
use strict; use warnings; use Encode qw(decode FB_DEFAULT);
use Cwd qw(abs_path); use File::Basename qw(dirname); use File::Temp qw(tempfile);
no warnings "newline";
my $list = shift @ARGV;
my $all_tracked = length $list;
my @files = @ARGV;
if ($all_tracked) { open my $l, "<", $list or die "cannot read list\n"; local $/ = "\0"; while (my $f = <$l>) { chomp $f; push @files, $f } }
my $always = qr/[\x{202A}-\x{202E}\x{2066}-\x{2069}\x{E0000}-\x{E007F}\x{E0100}-\x{E01EF}]/;
my $strict = qr/[\x{200B}-\x{200F}\x{2060}-\x{2064}\x{FEFF}\x{00AD}\x{180E}]/;
my %name = (0x200B=>"ZERO WIDTH SPACE",0x200C=>"ZERO WIDTH NON-JOINER",0x200D=>"ZERO WIDTH JOINER",0x200E=>"LEFT-TO-RIGHT MARK",0x200F=>"RIGHT-TO-LEFT MARK",0x202A=>"LRE",0x202B=>"RLE",0x202C=>"PDF",0x202D=>"LRO",0x202E=>"RLO",0x2060=>"WORD JOINER",0x2066=>"LRI",0x2067=>"RLI",0x2068=>"FSI",0x2069=>"PDI",0xFEFF=>"ZERO WIDTH NO-BREAK SPACE",0x00AD=>"SOFT HYPHEN",0x180E=>"MONGOLIAN VOWEL SEPARATOR",0x000D=>"LONE CARRIAGE RETURN",0x0085=>"NEXT LINE",0x2028=>"LINE SEPARATOR",0x2029=>"PARAGRAPH SEPARATOR");
sub label { my $c = shift; return $name{$c} // ($c >= 0xE0000 && $c <= 0xE007F ? "TAG CHARACTER" : $c >= 0xE0100 ? "VARIATION SELECTOR SUPPLEMENT" : $c >= 0x2061 && $c <= 0x2064 ? "INVISIBLE OPERATOR" : "INVISIBLE") }
my $line_breaks = qr/\r(?!\n)|[\x{0085}\x{2028}\x{2029}]/;
my $well_formed_utf8 = qr/[\xC2-\xDF][\x80-\xBF]|\xE0[\xA0-\xBF][\x80-\xBF]|[\xE1-\xEC\xEE\xEF][\x80-\xBF]{2}|\xED[\x80-\x9F][\x80-\xBF]|\xF0[\x90-\xBF][\x80-\xBF]{2}|[\xF1-\xF3][\x80-\xBF]{3}|\xF4[\x80-\x8F][\x80-\xBF]{2}/;
sub replace_stray_bytes { my $s = shift; $s =~ s{($well_formed_utf8)|[\x80-\xFF]}{$1 // "\xEF\xBF\xBD"}ge; return $s }
sub head_of { my ($path, $bytes) = @_; open my $h, "<:raw", $path or return ""; my $head = ""; read $h, $head, $bytes; return $head }
my %media = (png => qr/\A\x89PNG\r\n\x1a\n/, jpg => qr/\A\xFF\xD8\xFF/, gif => qr/\AGIF8[79]a/, webp => qr/\ARIFF.{4}WEBP/s, pdf => qr/\A%PDF-/);
$media{jpeg} = $media{jpg};
# Compressed data spells these characters by chance. The name alone would let any text through, and so would the first bytes alone.
sub is_media { my $f = shift; my ($type) = $f =~ /\.(png|jpe?g|gif|webp|pdf)\z/i or return 0; return head_of($f, 12) =~ $media{lc $type} }
sub in_ci_or_agent_dir { my $f = shift; return $f =~ m{(^|/)\.(claude|github)/} }
sub is_strict { my $f = shift; return $f =~ m{(^|/)(CLAUDE(\.local)?\.md|AGENTS\.md|\.mcp\.json|\.cursorrules)$}i || in_ci_or_agent_dir($f) || $f =~ m{(^|/)\.cursor/} || $f =~ m{(^|/)docs/plan/} || $f =~ m{\.(md|mdc|txt)$}i }
my ($found, $bad) = (0, 0);
my $unseen = qr/[\p{Cc}\p{Bidi_Control}\x{2028}\x{2029}]|$always|$strict/;
sub escaped { return join "", map { sprintf "\\x%02X", $_ } unpack "C*", shift }
sub shown {
  my $s = shift;
  $s =~ s{($well_formed_utf8)|([\x00-\x1F\x7F-\x9F])}{my ($char, $byte) = ($1, $2); defined $byte || decode("UTF-8", "$char") =~ $unseen ? escaped($char // $byte) : $char}ge;
  # A CI runner reads a command from "::" at the start of a line, after any spaces, and from "##[" anywhere in it.
  $s =~ s/:/\\x3A/ if decode("UTF-8", $s) =~ /\A\s*::/;
  $s =~ s/##\[/#\\x23[/g;
  return $s;
}
sub complain { print STDERR "check-hidden-unicode: ", @_, "\n"; $bad = 1 }
sub git_output { my ($script, @args) = @_; open my $p, "-|:raw", "bash", "-c", "set -o pipefail; exec 2>/dev/null; $script", "_", @args or return; local $/; my $out = <$p> // ""; close $p or return; return $out }
my (%loaded, %encoded);
sub load_encoded {
  my $top = shift;
  for my $from ([], ["--cached"]) {
    my $out = git_output(q{git -C "$1" ls-files -z | git -C "$1" check-attr "${@:2}" -z --stdin working-tree-encoding}, $top, @$from);
    return complain("cannot read the git index in ", shown($top)) unless defined $out;
    my @fields = split /\0/, $out;
    while (my ($path, $attr, $value) = splice @fields, 0, 3) {
      next if ($value // "") =~ /\A(unspecified|unset)\z/;
      my @s = lstat "$top/$path" or next;
      $encoded{"$s[0]:$s[1]"} = [$top, $path];
    }
  }
}
sub encoded_entry {
  my $f = shift;
  my $top = abs_path(dirname($f));
  $top = dirname($top) while !-e "$top/.git" && $top ne "/";
  return unless -e "$top/.git";
  load_encoded($top) unless $loaded{$top}++;
  my @s = stat $f;
  return $encoded{"$s[0]:$s[1]"};
}
sub temp_copy {
  my $text = shift;
  my ($h, $copy) = tempfile(UNLINK => 1);
  binmode $h; print {$h} $text; close $h or return;
  return $copy;
}
sub index_copy {
  my $entry = shift;
  return temp_copy(git_output(q{git -C "$1" cat-file blob ":0:./$2"}, @$entry) // return);
}
sub narrow_copy {
  my $f = shift;
  open my $h, "<:raw", $f or return;
  local $/;
  my $text = <$h> // "";
  $text =~ tr/\0//d;
  $text =~ s/\A(\xFF\xFE|\xFE\xFF)//;
  return temp_copy($text);
}
sub name_submodules {
  my $out = git_output(q{git ls-files -s -z}) // return complain("cannot read the git index");
  my %seen;
  for (split /\0/, $out) {
    my ($path) = /\A160000 [^\t]*\t(.*)\z/s or next;
    print STDERR "check-hidden-unicode: not checked, submodule ", shown($path), "\n" if in_ci_or_agent_dir("$path/") && !$seen{$path}++;
  }
}
name_submodules() if $all_tracked;
# The Perl guess alone takes a script with many accented letters for binary, so a NUL byte is needed too.
# The narrowed copy of an encoded file holds no NUL, so it is never taken for binary.
sub is_binary { my $f = shift; return -s $f && -B $f && index(head_of($f, 8000), "\0") >= 0 }
sub scan {
  my ($f, $source, $strict_file, $reported) = @_;
  my $binary = is_binary($source);
  return if !$strict_file && $binary;
  my $check_breaks = in_ci_or_agent_dir($f) && (!$binary || $f =~ /\.ya?ml$/i);
  my $hidden = $check_breaks ? qr/$always|$strict|$line_breaks/ : qr/$always|$strict/;
  open my $h, "<:raw", $source or return complain("cannot read ", shown($f));
  my $n = 0;
  while (my $raw = <$h>) {
    $n++;
    my $line = decode("UTF-8", replace_stray_bytes($raw), FB_DEFAULT);
    $line =~ s/^\x{FEFF}// if $n == 1;
    while ($line =~ /($hidden)/g) {
      my $c = ord $1;
      next if !$strict_file && chr($c) !~ $always;
      next if $reported->{"$n:" . pos($line) . ":$c"}++;
      printf "%s:%d:%d: U+%04X %s\n", shown($f), $n, pos($line), $c, label($c);
      $found++;
    }
  }
  close $h;
}
for my $f (@files) {
  if (-l $f) { print STDERR "check-hidden-unicode: skipping ", shown($f), " (symbolic link)\n"; next }
  if (! -f $f) { complain(shown($f), " is not a regular file"); next }
  next if is_media($f);
  my $strict_file = is_strict($f);
  my %reported;
  my $entry = encoded_entry($f);
  if ($entry) {
    my $copy = index_copy($entry);
    if (defined $copy) { scan($f, $copy, $strict_file, \%reported) }
    else { complain("cannot read ", shown($f), " from the git index") }
  }
  my $checkout = $entry ? narrow_copy($f) : $f;
  if (defined $checkout) { scan($f, $checkout, $strict_file, \%reported) }
  else { complain("cannot read ", shown($f)) }
}
if ($found) { print STDERR "check-hidden-unicode: $found hidden, bidi or line break character(s) found. Remove them, or see docs/security-checks.md if one is intended.\n"; exit 1 }
exit($bad ? 2 : 0);
' -- "$list" "$@"
