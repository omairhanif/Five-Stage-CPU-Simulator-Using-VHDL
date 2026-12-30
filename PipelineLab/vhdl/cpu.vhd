library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.machine.all;

entity cpu is
  port(clk, reset, bypass : in std_logic;
       rom : in rom_type;
       length : in natural range 1 to 64;
       f,d,x,m,w : out natural range 0 to 64;
       stalled : out boolean;
       regs : out bank(0 to 7);
       ram : out bank(0 to 15);
       left_arg,right_arg,result_x,result_m,result_w : out octet;
       path_a,path_b : out natural range 0 to 2);
end;

architecture rtl of cpu is
  -- A zero instruction number means an empty stage. The stage registers
  -- carry the decoded controls and operands alongside the instruction ID.
  constant blank : decoded := (nop,0,0,0,x"00");
  signal id,ex,mem,wb : decoded := blank;
  signal fetched : unsigned(15 downto 0) := (others=>'0');
  signal ra,rb,latched,write_data : octet := x"00";
  signal pc : natural range 0 to 64 := 0;

  impure function read_reg(n : natural) return octet is
  begin
    -- WB is visible to ID in the same cycle.
    if writes(wb) and wb.rd=n then return write_data; end if;
    return regs(n);
  end;

  function route(n : natural; enabled : std_logic; recent, older : decoded) return natural is
  begin
    if enabled='1' then
      if writes(recent) and recent.rd=n then return 1; end if;
      if writes(older) and older.rd=n then return 2; end if;
    end if;
    return 0;
  end;
begin
  f <= pc;
  id <= decode(fetched);
  stalled <= (depends(id,ex) and (bypass='0' or ex.op=load))
             or (depends(id,mem) and bypass='0');

  -- EX: take the newest available value for each input.
  path_a <= route(ex.a,bypass,mem,wb);
  path_b <= route(ex.b,bypass,mem,wb);
  with path_a select left_arg <= latched when 1, write_data when 2, ra when others;
  with path_b select right_arg <= latched when 1, write_data when 2, rb when others;
  with ex.op select result_x <=
    left_arg + right_arg when add,
    left_arg - right_arg when sub,
    left_arg and right_arg when band,
    left_arg or right_arg when bor,
    left_arg xor right_arg when bxor,
    left_arg when store,
    ex.imm when others;

  -- MEM: the read data becomes available for forwarding at WB.
  result_m <= ram(to_integer(mem.imm(3 downto 0))) when mem.op=load else latched;
  result_w <= write_data;

  process(clk)
  begin
    if rising_edge(clk) then
      if reset='1' then
        pc<=1; d<=0; x<=0; m<=0; w<=0;
        fetched<=(others=>'0'); ex<=blank; mem<=blank; wb<=blank;
        regs<=(others=>x"00"); ram<=(others=>x"00");
        ra<=x"00"; rb<=x"00"; latched<=x"00"; write_data<=x"00";
      else
        -- WB and MEM finish even when the front of the pipeline waits.
        if writes(wb) then regs(wb.rd)<=write_data; end if;
        if mem.op=store then ram(to_integer(mem.imm(3 downto 0)))<=latched; end if;
        w<=m; wb<=mem; write_data<=result_m;
        m<=x; mem<=ex; latched<=result_x;
        if stalled then
          x<=0; ex<=blank; -- hold PC and IF/ID, insert one bubble
        else
          x<=d; ex<=id; ra<=read_reg(id.a); rb<=read_reg(id.b);
          d<=pc;
          if pc=0 then fetched<=(others=>'0');
          else fetched<=rom(pc); end if;
          if pc=length then pc<=0;
          elsif pc/=0 then pc<=pc+1; end if;
        end if;
      end if;
    end if;
  end process;
end;
