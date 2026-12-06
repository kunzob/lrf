library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Two-cycle issue cadence matches the legacy transfer throughput. RAM inputs,
-- payload capture, clear and commit all belong to the RAM clock domain.
entity ram_transfer is port(
 clk,rst_n,request:in std_logic;
 raw_i,filtered_i,old_i:in std_logic_vector(63 downto 0);
 busy,read_en,clear_we,commit_we:out std_logic;
 read_addr,clear_addr,commit_addr:out std_logic_vector(11 downto 0);
 raw_o,filtered_o,sum_o:out std_logic_vector(63 downto 0));
end;
architecture rtl of ram_transfer is
 signal reset_meta,reset_sync:std_logic;
 signal req_meta,req_sync,req_prev:std_logic;
 signal running,issue,valid0,valid1,write_pending:std_logic;
 signal addr,a0,a1:unsigned(11 downto 0);
 attribute altera_attribute:string;
 attribute altera_attribute of req_meta,req_sync,reset_meta,reset_sync:signal is
  "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS";
begin
 process(clk,rst_n) begin
  if rst_n='0' then reset_meta<='1';reset_sync<='1';
  elsif rising_edge(clk) then reset_meta<='0';reset_sync<=reset_meta;end if;
 end process;
 read_addr<=std_logic_vector(addr);read_en<=running;
 busy<=running or valid0 or valid1 or write_pending;
 commit_we<=write_pending;
 process(clk,reset_sync) begin
  if reset_sync='1' then
   req_meta<='0';req_sync<='0';req_prev<='0';running<='0';issue<='0';
   valid0<='0';valid1<='0';write_pending<='0';clear_we<='0';
   addr<=(others=>'0');a0<=(others=>'0');a1<=(others=>'0');
   clear_addr<=(others=>'0');commit_addr<=(others=>'0');
   raw_o<=(others=>'0');filtered_o<=(others=>'0');sum_o<=(others=>'0');
  elsif rising_edge(clk) then
   req_meta<=request;req_sync<=req_meta;req_prev<=req_sync;
   valid0<=running and issue;valid1<=valid0;
   a0<=addr;a1<=a0;
   clear_we<='0';write_pending<=valid1;
   if valid1='1' then
    raw_o<=raw_i;filtered_o<=filtered_i;
    for k in 0 to 3 loop
     sum_o(16*k+15 downto 16*k)<=std_logic_vector(unsigned(old_i(16*k+15 downto 16*k))+unsigned(filtered_i(16*k+15 downto 16*k)));
    end loop;
    clear_addr<=std_logic_vector(a1);commit_addr<=std_logic_vector(a1);clear_we<='1';
   end if;
   if running='1' then
    issue<=not issue;
    if issue='1' then
     -- Keep address stable through both RAM edges; advance on intervening edge.
     if addr=x"EA4" then running<='0';end if;
    else addr<=addr+1;
    end if;
   elsif req_sync='1' and req_prev='0' then
    running<='1';issue<='1';addr<=(others=>'0');
    -- Legacy transfer clears FFF before word0. Its stale startup write to
    -- longRAM FFF is deliberately omitted (outside the 15000-bin CPU scan).
    clear_addr<=x"FFF";clear_we<='1';
   end if;
  end if;
 end process;
end;
