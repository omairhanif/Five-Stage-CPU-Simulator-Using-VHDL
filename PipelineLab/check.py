"""Compare GHDL runs against a simple sequential reference."""
import random
from lab import simulate, EXAMPLES, OPS

def check(src):
    data=simulate(src)
    r,ram=[0]*8,[0]*16
    for line in data["lines"]:
        op,*args=line.replace(',','').split()
        if op=='NOP': continue
        dest=int(args[0][1])
        if op=='STORE': ram[int(args[1][1:-1])]=r[dest]
        elif op=='LOAD': r[dest]=ram[int(args[1][1:-1])]
        elif op=='LDI': r[dest]=int(args[1])
        else:
            a,b=[r[int(x[1])] for x in args[1:]]
            r[dest]=dict(ADD=a+b,SUB=a-b,AND=a&b,OR=a|b,XOR=a^b)[op]%256
        r[0]=0
    for run in data['runs']:
        assert run[-1][13:]==r+ram, (src,run[-1],r,ram)
        assert len(run)==len(data['lines'])+4+sum(row[5] for row in run)
        assert [row[4] for row in run if row[4]]==list(range(1,len(data['lines'])+1))
    return [len(run) for run in data['runs']]

def instruction():
    op=random.choice(OPS)
    d,a,b=[random.randrange(8) for _ in range(3)]
    if op=='NOP': return op
    if op=='LDI': return f'LDI R{d}, {random.randrange(256)}'
    if op in ('LOAD','STORE'): return f'{op} R{d}, [{a}]'
    return f'{op} R{d}, R{a}, R{b}'

if __name__=='__main__':
    random.seed(42)
    for name,src in EXAMPLES.items():
        print(name,check(src))
    assert check('LDI R1, 2\nLDI R1, 7\nADD R2, R1, R1')==[9,7]
    assert check('LOAD R1, [0]\nADD R2, R1, R1')==[8,7]
    check('NOP')
    for _ in range(20):
        check('\n'.join(instruction() for i in range(64)))
    print('27 programs passed in both modes.')
