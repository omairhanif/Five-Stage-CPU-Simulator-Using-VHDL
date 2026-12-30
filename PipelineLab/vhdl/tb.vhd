library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use work.machine.all;

entity tb is end;
architecture simulation of tb is
  signal clk,rst,bypass : std_logic := '0';
  signal rom : rom_type := (others=>(others=>'0'));
  signal n : natural range 1 to 64 := 1;
  signal f,d,x,m,w : natural range 0 to 64 := 0;
  signal pa,pb : natural range 0 to 2 := 0;
  signal stall : boolean;
  signal regs : bank(0 to 7);
  signal ram : bank(0 to 15);
  signal a,b,y,z,q : octet;
begin
  dut: entity work.cpu port map(clk,rst,bypass,rom,n,f,d,x,m,w,stall,
                                regs,ram,a,b,y,z,q,pa,pb);
  process
    file program : text open read_mode is "program.txt";
    file trace : text open write_mode is "trace.txt";
    variable l,row : line;
    variable size,word,mode : integer;
    procedure put(v : integer) is
    begin write(row,v); write(row,string'(" ")); end;
    procedure tick is
    begin clk<='1'; wait for 5 ns; clk<='0'; wait for 5 ns; end;
  begin
    readline(program,l); read(l,size); read(l,mode);
    n<=size;
    if mode=1 then bypass<='1'; end if;
    for i in 1 to size loop
      readline(program,l); read(l,word); rom(i)<=to_unsigned(word,16);
    end loop;
    rst<='1'; wait for 5 ns; tick; rst<='0';
    for cycle in 1 to 200 loop
      -- Capture active stages before the edge and committed state after it.
      put(f); put(d); put(x); put(m); put(w); put(boolean'pos(stall));
      put(pa); put(pb); put(to_integer(a)); put(to_integer(b));
      put(to_integer(y)); put(to_integer(z)); put(to_integer(q));
      tick;
      for i in regs'range loop put(to_integer(regs(i))); end loop;
      for i in ram'range loop put(to_integer(ram(i))); end loop;
      writeline(trace,row);
      if f+d+x+m+w=0 then std.env.finish; end if;
    end loop;
    assert false report "Pipeline failed to drain" severity failure;
    wait;
  end process;
end;
