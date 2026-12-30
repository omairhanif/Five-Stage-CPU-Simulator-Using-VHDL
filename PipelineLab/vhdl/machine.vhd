library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package machine is
  subtype octet is unsigned(7 downto 0);
  type bank is array(natural range <>) of octet;
  type rom_type is array(1 to 64) of unsigned(15 downto 0);
  -- Numeric opcode = position in this enumeration.
  type operation is (nop, ldi, add, sub, band, bor, bxor, load, store);
  type decoded is record
    op : operation;
    rd, a, b : natural range 0 to 7;
    imm : octet;
  end record;
  function decode(w : unsigned(15 downto 0)) return decoded;
  function writes(i : decoded) return boolean;
  function depends(consumer, producer : decoded) return boolean;
end package;

package body machine is
  function decode(w : unsigned(15 downto 0)) return decoded is
    variable i : decoded;
  begin
    i.op := operation'val(to_integer(w(15 downto 12)));
    i.rd := to_integer(w(11 downto 9));
    i.a := 0;
    i.b := 0;
    i.imm := w(7 downto 0);
    if i.op >= add and i.op <= bxor then
      i.a := to_integer(w(8 downto 6));
      i.b := to_integer(w(5 downto 3));
    elsif i.op = store then
      i.a := i.rd; -- the first field is a source for STORE
    end if;
    return i;
  end;

  function writes(i : decoded) return boolean is
  begin
    return i.op /= nop and i.op /= store and i.rd /= 0;
  end;

  function depends(consumer, producer : decoded) return boolean is
  begin
    return writes(producer) and
      (consumer.a = producer.rd or consumer.b = producer.rd);
  end;
end package body;
