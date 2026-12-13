library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pkg_rpb.all;

entity acq_diagnostics is port(
 rst_n,cpu_clk,sample_clk,ram_clk:in std_logic;
 control:in std_logic_vector(1 downto 0); words:out diag_words_t;
 phase:in std_logic_vector(1 downto 0);shot,window_on:in std_logic;
 m_count:in std_logic_vector(11 downto 0);next_samples:in std_logic_vector(3 downto 0);
 ram_we:in std_logic;ram_addr:in std_logic_vector(11 downto 0);samples:in std_logic_vector(3 downto 0);
 ram_old,ram_new:in std_logic_vector(63 downto 0);transferring,long_we:in std_logic;
 long_addr:in std_logic_vector(11 downto 0);transfer_raw,transfer_filtered:in std_logic_vector(63 downto 0);
 phase_clk,phase_shot:in std_logic);
end;
architecture monitor of acq_diagnostics is
 type counters_t is array(natural range <>) of unsigned(31 downto 0);
 signal sc:counters_t(0 to 23);signal rc:counters_t(0 to 39);
 signal pc:counters_t(0 to 3);signal p_over:std_logic;
 signal ctl_p_meta,ctl_p,ack_p,ack_p_meta,ack_p_cpu:std_logic_vector(1 downto 0);
 signal ctl_s_meta,ctl_s,ctl_r_meta,ctl_r:std_logic_vector(1 downto 0);
 signal ack_s,ack_r:std_logic_vector(1 downto 0);
 signal ack_s_meta,ack_s_cpu,ack_r_meta,ack_r_cpu:std_logic_vector(1 downto 0);
 signal s_over,r_over:std_logic;
 signal snap:diag_words_t;signal valid:std_logic;signal epoch:unsigned(31 downto 0);
 signal settle:integer range 0 to 4;
 -- 261214 timing fix: reset released per clock domain
 signal rst_p_n,rst_s_n,rst_r_n,rst_c_n:std_logic;
 type shadow_t is array(0 to 5) of std_logic_vector(63 downto 0);
 signal shadow:shadow_t;signal known:std_logic_vector(5 downto 0);
 type bins_t is array(0 to 5) of integer;
 constant bins:bins_t:=(7369,7370,7371,7373,7374,7375);
 attribute altera_attribute:string;
 attribute altera_attribute of ctl_s_meta,ctl_s,ctl_r_meta,ctl_r,ack_s_meta,ack_s_cpu,ack_r_meta,ack_r_cpu,ctl_p_meta,ctl_p,ack_p_meta,ack_p_cpu:signal is "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS";
 -- Saturation plus sticky overflow: a wrapped total must never look valid.
 procedure add(variable v:inout unsigned(31 downto 0);n:in natural;variable overflow:inout std_logic) is
  variable sum:unsigned(32 downto 0);
 begin
  sum:=('0'&v)+to_unsigned(n,33);
  if sum(32)='1' then v:=(others=>'1');overflow:='1';else v:=sum(31 downto 0);end if;
 end;
begin
 rs_p: entity work.rst_sync port map(CLK=>phase_clk, ARST_N_I=>rst_n,RST_N_O=>rst_p_n);
 rs_s: entity work.rst_sync port map(CLK=>sample_clk,ARST_N_I=>rst_n,RST_N_O=>rst_s_n);
 rs_r: entity work.rst_sync port map(CLK=>ram_clk,   ARST_N_I=>rst_n,RST_N_O=>rst_r_n);
 rs_c: entity work.rst_sync port map(CLK=>cpu_clk,   ARST_N_I=>rst_n,RST_N_O=>rst_c_n);
 process(phase_clk,rst_p_n)
  variable v:counters_t(0 to 3);variable ov:std_logic;
 begin
  if rst_p_n='0' then ctl_p_meta<="00";ctl_p<="00";ack_p<="00";pc<=(others=>(others=>'0'));p_over<='0';
  elsif rising_edge(phase_clk) then
   ctl_p_meta<=control;ctl_p<=ctl_p_meta;ack_p<=ctl_p;
   if ctl_p="00" then pc<=(others=>(others=>'0'));p_over<='0';
   elsif ctl_p="01" and phase_shot='1' then
    v:=pc;ov:=p_over;add(v(to_integer(unsigned(phase))),1,ov);pc<=v;p_over<=ov;
   end if;
  end if;
 end process;
 process(sample_clk,rst_s_n)
  variable v:counters_t(0 to 23);variable ov:std_logic;variable a,n:integer;
 begin
  if rst_s_n='0' then
   ctl_s_meta<="00";ctl_s<="00";ack_s<="00";sc<=(others=>(others=>'0'));s_over<='0';
  elsif rising_edge(sample_clk) then
   ctl_s_meta<=control;ctl_s<=ctl_s_meta;ack_s<=ctl_s;
   if ctl_s="00" then sc<=(others=>(others=>'0'));s_over<='0';
   elsif ctl_s="01" then
    v:=sc;ov:=s_over;
    if shot='1' then add(v(to_integer(unsigned(phase))),1,ov);end if;
    -- Values loaded into d, delayed address and window on this sample edge.
    -- They are the intended next75MHz write-request inputs, not an async read.
    if unsigned(m_count)=0 or (window_on='1' and unsigned(m_count)/=16#EA5#) then
     add(v(9),1,ov);n:=0;a:=to_integer(unsigned(m_count))-1;
     for lane in 0 to 3 loop
      if next_samples(lane)='1' then add(v(4+lane),1,ov);n:=n+1;end if;
     end loop;
     if n>0 then add(v(8),1,ov);end if;
     for k in 0 to 5 loop
      if a=bins(k)/4 and next_samples(3-(bins(k) mod 4))='1' then add(v(10+k),1,ov);end if;
     end loop;
     -- Split-bin counters indexed by selected phase at this sample/address
     -- observation edge; they do not change sample data, phase or address.
     if next_samples(1)='1' then
      if a=1842 then add(v(16+2*to_integer(unsigned(phase))),1,ov);
      elsif a=1843 then add(v(17+2*to_integer(unsigned(phase))),1,ov);end if;
     end if;
    end if;
    sc<=v;s_over<=ov;
   end if;
  end if;
 end process;
 process(ram_clk,rst_r_n)
  variable v:counters_t(0 to 39);variable ov:std_logic;variable a,j,n:integer;
 begin
  if rst_r_n='0' then
   ctl_r_meta<="00";ctl_r<="00";ack_r<="00";rc<=(others=>(others=>'0'));r_over<='0';
   shadow<=(others=>(others=>'0'));known<=(others=>'0');
  elsif rising_edge(ram_clk) then
   ctl_r_meta<=control;ctl_r<=ctl_r_meta;ack_r<=ctl_r;
   if ctl_r="00" then
    rc<=(others=>(others=>'0'));r_over<='0';known<=(others=>'0');shadow<=(others=>(others=>'0'));
   elsif ctl_r="01" then
    v:=rc;ov:=r_over;
    if ram_we='1' then
     add(v(4),1,ov);n:=0;a:=to_integer(unsigned(ram_addr));
     for lane in 0 to 3 loop
      if samples(lane)='1' then add(v(lane),1,ov);n:=n+1;end if;
     end loop;
     if n=0 then add(v(5),1,ov);end if;
     if transferring='1' then add(v(6),1,ov);end if;
     for k in 0 to 5 loop
      if a=bins(k)/4 and samples(3-(bins(k) mod 4))='1' then add(v(10+k),1,ov);end if;
     end loop;
     if a>=1840 and a<=1845 then
      j:=a-1840;
      if known(j)='1' then
       add(v(7),1,ov);
       if ram_old/=shadow(j) then
        add(v(8),1,ov);if v(9)(31)='0' then v(9):=(others=>'0');v(9)(31):='1';v(9)(11 downto 0):=unsigned(ram_addr);end if;
       end if;
      end if;
      shadow(j)<=ram_new;known(j)<='1';
     end if;
    end if;
    if long_we='1' then
     add(v(16),1,ov);a:=to_integer(unsigned(long_addr));
     for lane in 0 to 3 loop
      add(v(17+lane),to_integer(unsigned(transfer_raw(lane*16+15 downto lane*16))),ov);
      add(v(21+lane),to_integer(unsigned(transfer_filtered(lane*16+15 downto lane*16))),ov);
     end loop;
     for k in 0 to 5 loop
      j:=3-(bins(k) mod 4);
      if a=bins(k)/4 then
       add(v(25+k),to_integer(unsigned(transfer_raw(j*16+15 downto j*16))),ov);
       add(v(31+k),to_integer(unsigned(transfer_filtered(j*16+15 downto j*16))),ov);
      end if;
     end loop;
     if a>=1840 and a<=1845 then
      j:=a-1840;
      if known(j)='1' then
       add(v(37),1,ov);
       if transfer_raw/=shadow(j) then
        add(v(38),1,ov);if v(39)(31)='0' then v(39):=(others=>'0');v(39)(31):='1';v(39)(11 downto 0):=unsigned(long_addr);end if;
       end if;
      end if;
      -- Transfer clears short RAM. First subsequent write learns its actual old
      -- value; do not assume a clear completed solely because long WE asserted.
      known(j)<='0';
     end if;
    end if;
    rc<=v;r_over<=ov;
   end if;
  end if;
 end process;
 process(cpu_clk,rst_c_n)
 begin
  if rst_c_n='0' then
   ack_s_meta<="00";ack_s_cpu<="00";ack_r_meta<="00";ack_r_cpu<="00";
   ack_p_meta<="00";ack_p_cpu<="00";
   snap<=(others=>(others=>'0'));valid<='0';epoch<=(others=>'0');settle<=0;
  elsif rising_edge(cpu_clk) then
   ack_s_meta<=ack_s;ack_s_cpu<=ack_s_meta;ack_r_meta<=ack_r;ack_r_cpu<=ack_r_meta;
   ack_p_meta<=ack_p;ack_p_cpu<=ack_p_meta;
   if control/="11" then valid<='0';settle<=0;
   elsif ack_s_cpu="11" and ack_r_cpu="11" and ack_p_cpu="11" and valid='0' then
    if settle<4 then settle<=settle+1;
    else
     for i in 0 to 15 loop snap(4+i)<=std_logic_vector(sc(i));end loop;
     for i in 0 to 7 loop snap(68+i)<=std_logic_vector(sc(16+i));end loop;
     for i in 0 to 39 loop snap(20+i)<=std_logic_vector(rc(i));end loop;
     for i in 0 to 3 loop snap(64+i)<=std_logic_vector(pc(i));end loop;
     snap(60)<=(31 downto 3=>'0')&p_over&r_over&s_over;
     epoch<=epoch+1;valid<='1';
    end if;
   end if;
  end if;
 end process;
 process(snap,valid,epoch,control,ack_s_cpu,ack_r_cpu,ack_p_cpu)
  variable v:diag_words_t;
 begin
  v:=snap;v(0):=x"54444336";v(1):=(others=>'0');v(1)(0):=valid;
  if ack_s_cpu="01" then v(1)(1):='1';end if;
  if ack_r_cpu="01" then v(1)(2):='1';end if;
  if ack_s_cpu="00" then v(1)(3):='1';end if;
  if ack_r_cpu="00" then v(1)(4):='1';end if;
  if ack_s_cpu="11" then v(1)(5):='1';end if;
  if ack_r_cpu="11" then v(1)(6):='1';end if;
  if ack_p_cpu="01" then v(1)(7):='1';end if;
  if ack_p_cpu="00" then v(1)(8):='1';end if;
  if ack_p_cpu="11" then v(1)(9):='1';end if;
  v(2):=std_logic_vector(epoch);v(3):=(31 downto 2=>'0')&control;
  v(62):=x"20261117";words<=v;
 end process;
end;
