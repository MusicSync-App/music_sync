"""A radio for tests: an endless silent MP3 whose ICY title changes every 12 seconds (needs ffmpeg once)."""
import http.server, itertools, os, subprocess, tempfile, time
MP3 = os.path.join(tempfile.gettempdir(), 'icy_demo.mp3')
if not os.path.exists(MP3): subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'lavfi', '-i', 'anullsrc=r=44100:cl=stereo', '-t', '60', '-b:a', '128k', MP3], check=True)
DATA = open(MP3, 'rb').read(); META = 16000
TITLES = ['Radio România Folclor', 'Maria Tănase - Ciuleandra', 'Grigore Leșe - Cântec de cătănie din Țara Lăpușului', 'Gheorghe Zamfir - Doină de jale']
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        icy = self.headers.get('Icy-MetaData') == '1'
        print('listener, metadata asked:', icy, flush=True)
        self.send_response(200); self.send_header('Content-Type', 'audio/mpeg'); self.send_header('icy-name', 'Demo')
        if icy: self.send_header('icy-metaint', str(META))
        self.end_headers(); pos = 0; last = None; t0 = time.time(); sent = 0
        try:
            while True:
                self.wfile.write((DATA + DATA)[pos:pos + META]); pos = (pos + META) % len(DATA); sent += META
                if icy:
                    t = TITLES[int((time.time() - t0) / 12) % len(TITLES)]
                    m = b'' if t == last else f"StreamTitle='{t}';".encode(); last = t
                    m += b'\0' * (-len(m) % 16); self.wfile.write(bytes([len(m) // 16]) + m)
                time.sleep(max(0, sent / 16000 - (time.time() - t0) - 12))
        except OSError: pass
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(('0.0.0.0', 8123), H).serve_forever()
