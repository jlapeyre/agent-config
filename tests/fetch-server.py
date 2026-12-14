"""HTTP test server for tests/test-fetch.sh: serves the files in DIR on 127.0.0.1.

usage: python3 -I fetch-server.py DIR PORTFILE

Listens on a free port chosen by the OS and, once listening, writes the port number to
PORTFILE (written to PORTFILE.tmp, then renamed, so a reader never sees a partial number).
Query parameters change the response:
  ct=TYPE   send Content-Type TYPE (ct= with no value: no Content-Type header)
  uniq=X    append "<!-- X -->" to the body, so that each URL has different content
  delay=S   wait S seconds before answering
  to=URL    redirect (302) to URL
"""
import mimetypes
import os
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, unquote, urlsplit

root, portfile = sys.argv[1:3]


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        u = urlsplit(self.path)
        q = {k: v[0] for k, v in parse_qs(u.query, keep_blank_values=True).items()}
        if 'delay' in q:
            time.sleep(float(q['delay']))
        if 'to' in q:
            self.send_response(302)
            self.send_header('Location', q['to'])
            self.send_header('Content-Length', '0')
            self.end_headers()
            return
        name = unquote(u.path).lstrip('/')
        path = os.path.join(root, name)
        if not name or '..' in name.split('/') or not os.path.isfile(path):
            self.send_error(404)
            return
        with open(path, 'rb') as f:
            body = f.read()
        if 'uniq' in q:
            body += b'\n<!-- %s -->\n' % q['uniq'].encode()
        ctype = q['ct'] if 'ct' in q else mimetypes.guess_type(name)[0] or 'application/octet-stream'
        self.send_response(200)
        if ctype:
            self.send_header('Content-Type', ctype)
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        try:
            self.wfile.write(body)
        except ConnectionError:  # the client hung up, as curl does for a file over -m MB
            pass

    def log_message(self, *args):
        pass


server = ThreadingHTTPServer(('127.0.0.1', 0), Handler)
with open(portfile + '.tmp', 'w') as f:
    f.write('%d\n' % server.server_address[1])
os.replace(portfile + '.tmp', portfile)
server.serve_forever()
