#!/usr/bin/env bash
# Tests for agt-fetch, against a local test server (fetch-server.py, which can set any
# Content-Type). Skipped without pandoc, python3 or curl; PDF text and title checks are
# skipped without pdftotext and pdfinfo.
# shellcheck source=lib.sh
. "$(dirname -- "$0")/lib.sh"
for c in pandoc python3 curl; do
  command -v "$c" >/dev/null || { echo "skip test-fetch.sh: $c not installed"; exit 0; }
done
d=$(mktemp -d); pids=()
trap 'kill "${pids[@]}" 2>/dev/null; rm -rf "$d"' EXIT
mkdir -p "$d/www" "$d/ws"
{ echo '<!doctype html><html><head><title>Test Page</title><script>var secret_js=1;</script></head>'
  echo '<body><nav>site menu</nav><h1>Hello</h1><p>'
  for i in $(seq 200); do printf 'word%d ' "$i"; done
  echo '</p></body></html>'; } >"$d/www/page.html"
cp "$d/www/page.html" "$d/www/copy.html"
echo '<html><head><title>Tiny</title></head><body><p>Please enable JavaScript</p></body></html>' >"$d/www/tiny.html"
echo 'plain text' >"$d/www/notes.txt"
head -c 1200000 /dev/zero | tr '\0' a >"$d/www/big.txt"
printf '# Read me\n\nSome *markdown*\n' >"$d/www/readme.md"
printf 'binary\0\377\376 at a .md URL' >"$d/www/blob.md"
# ASP.NET WebForms style: the whole page is inside one <form>
{ echo '<!DOCTYPE html><html><head><title>WebForms</title></head><body>'
  echo '<form method="post" action="./article.aspx" id="aspnetForm">'
  echo '<input type="hidden" name="__VIEWSTATE" value="dDwtMTA4MzE0MjEwNTs7Pg==" />'
  echo '<select name="lang"><option>OptionOne</option><option>OptionTwo</option></select>'
  echo '<h1>Article</h1><p>'
  for i in $(seq 200); do printf 'formword%d ' "$i"; done
  echo '</p></form></body></html>'; } >"$d/www/form.html"
printf '# Word Title\n\nHello docx\n' | pandoc -f markdown -t docx -o "$d/www/report.docx"
printf 'Second Word file\n' | pandoc -f markdown -t docx -o "$d/www/word"
# a minimal one-page PDF with the text "Hello PDF" and the title "Test PDF"
python3 -I - "$d/www/doc.pdf" <<'PY'
import sys
stream = b'BT /F1 24 Tf 72 720 Td (Hello PDF) Tj ET'
objs = [b'<< /Type /Catalog /Pages 2 0 R >>',
        b'<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
        b'<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R'
        b' /Resources << /Font << /F1 5 0 R >> >> >>',
        b'<< /Length %d >>\nstream\n%s\nendstream' % (len(stream), stream),
        b'<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
        b'<< /Title (Test PDF) >>']
out, offsets = b'%PDF-1.4\n', []
for i, o in enumerate(objs, 1):
    offsets.append(len(out))
    out += b'%d 0 obj\n%s\nendobj\n' % (i, o)
xref = len(out)
out += b'xref\n0 %d\n0000000000 65535 f \n' % (len(objs) + 1)
out += b''.join(b'%010d 00000 n \n' % o for o in offsets)
out += b'trailer\n<< /Size %d /Root 1 0 R /Info 6 0 R >>\nstartxref\n%d\n%%%%EOF\n' % (len(objs) + 1, xref)
open(sys.argv[1], 'wb').write(out)
PY

# the server picks a free port and writes it to $d/port once it is listening
python3 -I "$T_ROOT/tests/fetch-server.py" "$d/www" "$d/port" & pids+=($!)
agt-until -t 10 -i 0.1 file "$d/port" >/dev/null || { echo "FAIL test server did not start"; exit 1; }
port=$(cat "$d/port")
U=http://127.0.0.1:$port
cd "$d/ws" || exit 1
md=sources/127.0.0.1-$port-page.md

check "save a page" 0 10 agt-fetch "$U/page.html"
expect "prints the .md path" "./$md"
expect "summary on stderr" "agt-fetch: saved ./$md (html"
check "header: url" 0 1 grep -qx "url: \"$U/page.html\"" "$md"
check "header: title" 0 1 grep -qx 'title: "Test Page"' "$md"
check "header: sha256" 0 1 grep -qE '^sha256: [0-9a-f]{64}$' "$md"
check "text converted" 0 1 grep -q '^# Hello' "$md"
check "script dropped" 1 1 grep -q secret_js "$md"
check "nav dropped" 1 1 grep -q 'site menu' "$md"
check "index: header + 1 row" 0 1 test "$(wc -l <sources/index.tsv)" = 2

check "same URL again: not refetched" 0 10 agt-fetch "$U/page.html"
expect "says already saved" "already saved $U/page.html"
check "index unchanged" 0 1 test "$(wc -l <sources/index.tsv)" = 2

check "identical content from another URL" 0 10 agt-fetch "$U/copy.html"
expect "points to the existing file" "identical content already saved as 127.0.0.1-$port-page.md"
check "no second copy" 1 1 test -e "sources/127.0.0.1-$port-copy.md"
check "index records the URL" 0 1 grep -q "$U/copy.html" sources/index.tsv

check "-f refetches into the same file" 0 10 agt-fetch -f "$U/page.html"
expect "saved again" "saved ./$md"
check "no -2 file" 1 1 test -e "sources/127.0.0.1-$port-page-2.md"

check "short page warns" 0 10 agt-fetch "$U/tiny.html"
expect "warning" "WARNING only"
expect "bot-check hint" "bot check, login or paywall"

check "-n NAME and -d DIR" 0 10 agt-fetch -d other -n mynotes "$U/notes.txt"
expect "named file" "other/mynotes.md"
check "plain text kept" 0 1 grep -qx 'plain text' other/mynotes.md
check "-f with -n overwrites NAME.md" 0 10 agt-fetch -d other -n mynotes -f "$U/notes.txt"
expect "same name" "other/mynotes.md"
check "no mynotes-2" 1 1 test -e other/mynotes-2.md

# URLs: curl must not treat [] and {} as globs; awk must not turn \b into a backspace
H=127.0.0.1-$port   # host part of default file names
check "[] in the URL" 0 10 agt-fetch -d url "$U/page.html?filter[name]=x"
expect "  saved" "saved url/$H-page.md"
check "{} in the URL" 0 10 agt-fetch -d url "$U/page.html?v={1,2}&uniq=braces"
expect "  saved" "saved url/$H-page-2.md"
check "  index has the URL as given" 0 1 grep -qF "	$U/page.html?v={1,2}&uniq=braces	" url/index.tsv
check "  fetched as given (no final_url)" 1 1 grep -q '^final_url:' "url/$H-page-2.md"
check "backslash in the URL" 0 10 agt-fetch -d url "$U/page.html?x=a\\b&uniq=backslash"
check "  again: found as already saved" 0 10 agt-fetch -d url "$U/page.html?x=a\\b&uniq=backslash"
expect "  says already saved" "already saved $U/page.html?x=a\\b"
check "redirect to file:// refused" 1 10 agt-fetch -d url "$U/page.html?to=file:///etc/hostname"

# kind of content: by first bytes and content, not only the Content-Type
check ".md served as octet-stream" 0 10 agt-fetch -d kind "$U/readme.md?ct=application/octet-stream"
expect "  is text" "saved kind/$H-readme.md (text,"
check "  markdown kept in NAME.md" 0 1 grep -qx 'Some \*markdown\*' "kind/$H-readme.md"
check "  no original copy" 1 1 grep -q '^original:' "kind/$H-readme.md"
check "binary at a .md URL" 0 10 agt-fetch -d kind "$U/blob.md?ct=application/octet-stream"
expect "  original kept as .bin, not .md" "original $H-blob.bin"
check "  original intact" 0 1 cmp -s "$d/www/blob.md" "kind/$H-blob.bin"
check "  NAME.md says why" 0 1 grep -qF "(binary content, application/octet-stream: not converted; the original is $H-blob.bin)" "kind/$H-blob.md"
check "HTML served as application/pdf" 0 10 agt-fetch -d kind "$U/page.html?ct=application/pdf"
expect "  is html" "(html,"
check "HTML with no Content-Type" 0 10 agt-fetch -d kind "$U/page.html?ct=&uniq=noct"
expect "  is html" "(html,"
check "PDF served as text/html" 0 10 agt-fetch -d kind "$U/doc.pdf?ct=text/html"
expect "  is pdf" "(pdf,"
expect "  original kept" "original $H-doc.pdf"
check "  original intact" 0 1 cmp -s "$d/www/doc.pdf" "kind/$H-doc.pdf"
if command -v pdftotext >/dev/null; then
  check "  text extracted" 0 1 grep -q 'Hello PDF' "kind/$H-doc.md"
else echo "skip PDF text check: pdftotext not installed"; fi
if command -v pdfinfo >/dev/null; then
  check "  title from the PDF" 0 1 grep -qx 'title: "Test PDF"' "kind/$H-doc.md"
else echo "skip PDF title check: pdfinfo not installed"; fi
check "Word file served as octet-stream" 0 10 agt-fetch -d kind "$U/report.docx?ct=application/octet-stream"
expect "  is docx" "(docx,"
check "  converted" 0 1 grep -q 'Hello docx' "kind/$H-report.md"
check "  original intact" 0 1 cmp -s "$d/www/report.docx" "kind/$H-report.docx"
check "Word Content-Type, URL without .docx" 0 10 agt-fetch -d kind \
  "$U/word?ct=application/vnd.openxmlformats-officedocument.wordprocessingml.document"
expect "  is docx" "(docx,"
check "  converted" 0 1 grep -q 'Second Word file' "kind/$H-word.md"

check "page inside a <form> (ASP.NET)" 0 10 agt-fetch -d form "$U/form.html"
out=$T_OUT
check "  article text kept" 0 1 grep -q formword200 "form/$H-form.md"
check "  no short-page warning" 1 1 grep -q WARNING <<<"$out"
check "  drop-down options dropped" 1 1 grep -q OptionOne "form/$H-form.md"

check "HTTP 404 -> 1" 1 10 agt-fetch "$U/missing.html"
expect "says HTTP 404" "HTTP 404"
check "nothing saved for 404" 1 1 bash -c 'ls sources | grep -q missing'
check "over -m MB -> 1" 1 10 agt-fetch -m 1 "$U/big.txt"
expect "says too large" "larger than 1 MB"
check "nothing saved when too large" 1 1 bash -c 'ls sources | grep -q big'
check "-m 0 -> 2" 2 1 agt-fetch -m 0 "$U/page.html"
expect "says at least 1" "-m needs a whole number of at least 1"
check "-t 0 -> 2" 2 1 agt-fetch -t 0 "$U/page.html"
expect "says at least 1" "-t needs a whole number of at least 1"
check "not http -> 2" 2 1 agt-fetch ftp://example.org/x
check "no URL -> 2" 2 1 agt-fetch
check "two URLs -> 2" 2 1 agt-fetch "$U/a" "$U/b"
check "-n with / -> 2" 2 1 agt-fetch -n a/b "$U/page.html"
t_done
