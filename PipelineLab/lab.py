"""Assemble a small teaching ISA and replay GHDL output on localhost."""
from pathlib import Path
import os, json, re, subprocess, tempfile, sys, webbrowser, shutil
from http.server import BaseHTTPRequestHandler, HTTPServer

ROOT = Path(__file__).resolve().parent
# Windows users can unpack the official GHDL archive into ./ghdl.
# Only this process and its children see the extra search path.
portable = ROOT / "ghdl" / "bin"
if os.name == "nt" and (portable / "ghdl.exe").is_file():
    os.environ["PATH"] = str(portable) + os.pathsep + os.environ.get("PATH", "")

EXAMPLES = {
    "First calculation": """LDI R1, 5
LDI R2, 3
ADD R3, R1, R2
SUB R4, R3, R2
STORE R4, [0]""",
    "Load-use hazard": """LDI R1, 7
STORE R1, [2]
LOAD R2, [2]
ADD R3, R2, R1
XOR R4, R3, R1
STORE R4, [3]""",
    "Independent instructions": """LDI R1, 12
LDI R2, 9
LDI R3, 6
LDI R4, 3
ADD R5, R1, R2
SUB R6, R2, R3
OR R7, R3, R4""",
    "Bitwise logic": """LDI R1, 170
LDI R2, 15
AND R3, R1, R2
OR R4, R1, R2
XOR R5, R1, R2
LDI R6, 255
ADD R7, R6, R0
SUB R6, R0, R7"""
}
OPS = "NOP LDI ADD SUB AND OR XOR LOAD STORE".split()

def assemble(source):
    words, lines = [], []
    for line_no, raw in enumerate(source.splitlines(), 1):
        s = raw.split(';')[0].strip().upper()
        if not s:
            continue
        op = s.split()[0]
        syntax = { "NOP": "", "LDI": r"R([0-7]), *([0-9]{1,3})",
                   "LOAD": r"R([0-7]), *\[([0-9]{1,2})\]",
                   "STORE": r"R([0-7]), *\[([0-9]{1,2})\]" }
        pattern = syntax.get(op, r"R([0-7]), *R([0-7]), *R([0-7])")
        args = ' '.join(s.split()[1:]).replace(' ,', ',')
        match = re.fullmatch(pattern, args)
        if op not in OPS or not match:
            raise ValueError(f"Line {line_no}: check the mnemonic, commas and operands. Use R0 to R7.")
        values = list(map(int, match.groups()))
        word = OPS.index(op) << 12
        if values:
            word |= values[0] << 9
            if len(values)==3:
                word |= values[1] << 6 | values[2] << 3
            else:
                limit = 255 if op=='LDI' else 15
                if values[1] > limit:
                    raise ValueError(f"Line {line_no}: value must be 0 to {limit}.")
                word |= values[1]
        words.append(word)
        lines.append((op+' '+args).strip())
    if not 1 <= len(words) <= 64:
        raise ValueError("Enter 1 to 64 instructions.")
    return lines, words

def simulate(source, wave=False):
    lines, words = assemble(source)
    result = dict(lines=lines, words=words, runs=[])
    with tempfile.TemporaryDirectory() as tmp:
        def ghdl(*args):
            p = subprocess.run(['ghdl', *args], cwd=tmp, capture_output=True,
                               text=True, timeout=30)
            if p.returncode:
                raise RuntimeError((p.stderr+p.stdout)[-1200:])
        ghdl('-a','--std=08',*[str(ROOT/'vhdl'/(name+'.vhd')) for name in ('machine','cpu','tb')])
        for mode in (0,1):
            Path(tmp,'program.txt').write_text(f'{len(words)} {mode}\n' +
                        ''.join(f'{w}\n' for w in words))
            extra = ['--vcd=trace.vcd'] if wave and mode else []
            ghdl('--elab-run','--std=08','tb',*extra)
            rows = Path(tmp,'trace.txt').read_text().splitlines()
            result['runs'].append([list(map(int,row.split())) for row in rows])
            if extra:
                shutil.copy(Path(tmp,'trace.vcd'), ROOT/'trace.vcd')
    return result

def build():
    data = {name:simulate(src) for name,src in EXAMPLES.items()}
    html = (ROOT/'gui.html').read_text(encoding='utf8')
    (ROOT/'PipelineLab.html').write_text(html.replace('/*DATA*/null',json.dumps(data)),encoding='utf8')

class Handler(BaseHTTPRequestHandler):
    def reply(self, content, kind, status=200):
        self.send_response(status)
        self.send_header('Content-Type',kind+'; charset=utf-8')
        self.end_headers()
        self.wfile.write(content.encode())
    def do_GET(self):
        if self.path!='/':
            return self.send_error(404)
        self.reply((ROOT/'PipelineLab.html').read_text(encoding='utf8'),'text/html')
    def do_POST(self):
        if (self.path!='/run' or self.headers.get('Origin')!=url or
            self.headers.get('Content-Type')!='application/json'):
            return self.send_error(403)
        try:
            size=int(self.headers['Content-Length'])
            if not 0<size<=16384:
                raise ValueError('Program too large')
            src=json.loads(self.rfile.read(size))
            self.reply(json.dumps(simulate(src)),'application/json')
        except Exception as err:
            self.reply(str(err),'text/plain',400)

if __name__=='__main__':
    if not shutil.which('ghdl'):
        sys.exit('GHDL missing. On Windows, check that ghdl\\bin\\ghdl.exe is beside lab.py in the project folder, or install GHDL on PATH.')
    if '--wave' in sys.argv:
        simulate(EXAMPLES['Load-use hazard'],True)
        print('Open trace.vcd in GTKWave')
    elif '--build' in sys.argv:
        build()
    else:
        build()
        with HTTPServer(('127.0.0.1',0),Handler) as server:
            url='http://127.0.0.1:'+str(server.server_port)
            print('Open',url,'   Stop with Ctrl+C',flush=True)
            webbrowser.open(url)
            try: server.serve_forever()
            except KeyboardInterrupt: pass
