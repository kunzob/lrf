library ieee;
use ieee.std_logic_1164.all;

-- Sequence-end is a request to finish, not permission for CPU histogram reads.
-- It precedes the final transfer in the existing P0 sequence generator.
entity acq_completion_guard is
 port(rst_n_i, test_start_i, ram_clk_i, cpu_clk_i: in std_logic;
      sequence_end_i, transfer_active_i, write_enable_i: in std_logic;
      legacy_mode_i: in std_logic := '0';
      complete_o: out std_logic);
end entity;

architecture rtl of acq_completion_guard is
 signal end_meta,end_sync,active_meta,active_sync:std_logic;
 signal saw_final_transfer,done_ram,done_meta,done_cpu:std_logic;
 signal legacy_meta,legacy_cpu,legacy_for_run:std_logic;
 signal ram_reset_meta,ram_reset_sync:std_logic;
 signal drain:integer range 0 to 1;
 attribute altera_attribute:string;
 attribute altera_attribute of end_meta,end_sync,active_meta,active_sync,
   done_meta,done_cpu,legacy_meta,legacy_cpu,ram_reset_meta,ram_reset_sync:signal is "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS";
begin
 process(ram_clk_i,rst_n_i,test_start_i)
 begin
  if rst_n_i='0' or test_start_i='1' then
   ram_reset_meta<='1';ram_reset_sync<='1';
  elsif rising_edge(ram_clk_i) then
   ram_reset_meta<='0';ram_reset_sync<=ram_reset_meta;
  end if;
 end process;
 -- Assert immediately, release only from the RAM clock domain. The second
 -- reset stage stays asserted while the first stage resolves on release.
 -- Downstream reset recovery/removal remains a normally timed RAM-clock path.
 process(ram_clk_i,ram_reset_sync)
 begin
  if ram_reset_sync='1' then
   end_meta<='0';end_sync<='0';active_meta<='0';active_sync<='0';
   saw_final_transfer<='0';done_ram<='0';drain<=0;
  elsif rising_edge(ram_clk_i) then
   end_meta<=sequence_end_i;end_sync<=end_meta;
   active_meta<=transfer_active_i;active_sync<=active_meta;
   if end_sync='0' then
    saw_final_transfer<='0';done_ram<='0';drain<=0;
   elsif active_sync='1' then
    saw_final_transfer<='1';drain<=0;
   elsif write_enable_i='1' then
    drain<=0;
   elsif saw_final_transfer='1' then
    -- Two write-free RAM edges after the synchronized active indication drops.
    -- The old long-WE is registered on this same RAM clock; no commit remains.
    if drain=1 then done_ram<='1';else drain<=1;end if;
   end if;
  end if;
 end process;
 process(cpu_clk_i,rst_n_i,test_start_i)
 begin
  if rst_n_i='0' or test_start_i='1' then
   done_meta<='0';done_cpu<='0';legacy_meta<='0';legacy_cpu<='0';
  elsif rising_edge(cpu_clk_i) then
   done_meta<=done_ram;done_cpu<=done_meta;
   legacy_meta<=sequence_end_i;legacy_cpu<=legacy_meta;
  end if;
 end process;
 -- Test mode is latched at acquisition start; writes during an acquisition
 -- cannot switch the completion source. Default/reset mode is guarded.
 process(cpu_clk_i,rst_n_i)
 begin
  if rst_n_i='0' then legacy_for_run<='0';
  elsif rising_edge(cpu_clk_i) then
   if test_start_i='1' then legacy_for_run<=legacy_mode_i;end if;
  end if;
 end process;
 complete_o<=legacy_cpu when legacy_for_run='1' else done_cpu;
end architecture;
