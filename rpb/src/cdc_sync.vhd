-- 261214 timing fix: clock-domain crossing helpers.
--   rst_sync : reset asserts asynchronously, releases on CLK after 3 edges.
--   sync_bit : two-stage synchronizer for a level or a pulse that lasts
--              at least two CLK periods.
-- SDC (cdc_sync.sdc) cuts only the paths into the first stages.

library ieee;
use ieee.std_logic_1164.all;

entity rst_sync is
  port(
    CLK      : in  std_logic;
    ARST_N_I : in  std_logic;
    RST_N_O  : out std_logic
  );
end rst_sync;

architecture rtl of rst_sync is
  signal rst_s : std_logic_vector(2 downto 0) := (others => '0');
begin
  process(ARST_N_I, CLK)
  begin
    if ARST_N_I = '0' then
      rst_s <= (others => '0');
    elsif rising_edge(CLK) then
      rst_s <= rst_s(1 downto 0) & '1';
    end if;
  end process;
  RST_N_O <= rst_s(2);
end rtl;

library ieee;
use ieee.std_logic_1164.all;

entity sync_bit is
  port(
    CLK   : in  std_logic;
    RST_N : in  std_logic;
    D     : in  std_logic;
    Q     : out std_logic
  );
end sync_bit;

architecture rtl of sync_bit is
  signal meta : std_logic := '0';
  signal sync : std_logic := '0';
begin
  process(RST_N, CLK)
  begin
    if RST_N = '0' then
      meta <= '0';
      sync <= '0';
    elsif rising_edge(CLK) then
      meta <= D;
      sync <= meta;
    end if;
  end process;
  Q <= sync;
end rtl;

library ieee;
use ieee.std_logic_1164.all;

-- status_sync : brings a multi-bit status value (counters read by the Nios)
--               into CLK. The output only takes a value that was sampled the
--               same on two consecutive edges, so a read never returns a mix
--               of old and new bits.
entity status_sync is
  generic(W : positive := 32);
  port(
    CLK   : in  std_logic;
    RST_N : in  std_logic;
    D     : in  std_logic_vector(W-1 downto 0);
    Q     : out std_logic_vector(W-1 downto 0)
  );
end status_sync;

architecture rtl of status_sync is
  signal s1, s2, q_r : std_logic_vector(W-1 downto 0) := (others => '0');
begin
  process(RST_N, CLK)
  begin
    if RST_N = '0' then
      s1  <= (others => '0');
      s2  <= (others => '0');
      q_r <= (others => '0');
    elsif rising_edge(CLK) then
      s1 <= D;
      s2 <= s1;
      if s1 = s2 then
        q_r <= s2;
      end if;
    end if;
  end process;
  Q <= q_r;
end rtl;
