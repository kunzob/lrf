-- 261209 Testbench: AD5683 frames on the shared RXM SPI bus (ad_spi_block +
-- the SCLK/SDI mux copied from rpb_top.vhd). Checks 24 falling edges, the
-- 24-bit word, AD5683 t4/t7/t11, with RXM 3.3 V off (rxm_io_ok = 0) and on.
-- Run: ghdl -a --std=08 -fsynopsys src/pkg_rpb.vhd src/ad_spi_block.vhd sim/tb_ad_bus.vhd
--      ghdl -e --std=08 -fsynopsys tb_ad_bus && ghdl -r --std=08 -fsynopsys tb_ad_bus
library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all;
use work.pkg_rpb.all;
entity tb_ad_bus is end;
architecture sim of tb_ad_bus is
  signal clk : CLK_Form;
  signal c50, hf : std_logic := '0';
  signal rstn : std_logic := '0';
  signal nreg : NIOSREG_Form;
  signal ad : AD_SPI_IF_Form;
  signal start : std_logic := '0';
  signal word : std_logic_vector(31 downto 0) := (others => '0');
  signal rxm_io_ok : std_logic := '0';
  signal ad_csn_sr : std_logic_vector(2 downto 0);
  signal ad_win, sclk, sdi, sync : std_logic;
  -- T-SPI stub (idle)
  constant t_csn : std_logic := '1'; constant t_clk : std_logic := '1'; constant t_mosi : std_logic := '1';
  signal errors : integer := 0;
  signal last_fall : time := 0 ns;
begin
  c50 <= not c50 after 10 ns;
  process(c50) begin if rising_edge(c50) then hf <= not hf after 1 ns; end if; end process;
  clk.main <= c50; clk.half <= hf;
  nreg.ad_spi_start_reg_v <= start; nreg.ad_spi_if_reg_v <= word;
  dut: entity work.ad_spi_block port map(RSTn_I => rstn, CLK_GI => clk, SPI_IF_GO => ad, NIOSREG_GI => nreg);
  -- copy of rpb_top.vhd (261209)
  process(rstn, c50) begin
    if rstn = '0' then ad_csn_sr <= (others => '1');
    elsif rising_edge(c50) then ad_csn_sr <= ad_csn_sr(1 downto 0) & ad.spi_if_csn after 1 ns; end if;
  end process;
  ad_win <= '1' when ad.spi_if_csn = '0' or ad_csn_sr /= "111" else '0';
  sclk <= ad.spi_if_clk when ad_win = '1' else '0' when rxm_io_ok = '0' else t_clk when t_csn = '0' else '1';
  sdi  <= ad.spi_if_mosi when ad_win = '1' else '0' when rxm_io_ok = '0' else t_mosi when t_csn = '0' else '1';
  sync <= ad.spi_if_csn;

  process(sclk) begin if falling_edge(sclk) then last_fall <= now; end if; end process;
  -- AD5683 model with timing checks
  model: process
    variable sh : std_logic_vector(23 downto 0); variable n : integer; variable tsync, tlast : time;
  begin
    wait until falling_edge(sync); tsync := now; n := 0;
    loop
      wait until falling_edge(sclk) or rising_edge(sync);
      if sync = '1' then exit; end if;
      if n = 0 and now - tsync < 10 ns then report "t4 violated" severity error; errors <= errors + 1; end if;
      sh := sh(22 downto 0) & sdi; n := n + 1; tlast := now;
    end loop;
    if now - tlast < 10 ns then report "t7 violated" severity error; end if;
    -- t11: no SCLK fall within 10 ns of SYNC rise
    tsync := now; wait for 10 ns;
    if last_fall >= tsync - 5 ns then report "t11 violated: SCLK fell at " & time'image(last_fall) severity error; errors <= errors + 1; end if;
    report "frame: edges=" & integer'image(n) & " word=0x" & to_hstring(sh) & " rxm_io_ok=" & std_logic'image(rxm_io_ok);
    if n /= 24 or sh /= word(23 downto 0) then report "FRAME ERROR" severity error; errors <= errors + 1; end if;
  end process;

  stim: process
    procedure wr(w : std_logic_vector(23 downto 0)) is begin
      wait until rising_edge(c50); word <= x"00" & w; start <= '1';
      wait until rising_edge(c50); wait until rising_edge(c50); wait until rising_edge(c50); start <= '0';
      wait for 2 us;
    end procedure;
  begin
    wait for 100 ns; rstn <= '1'; wait for 200 ns;
    rxm_io_ok <= '0'; wr(x"35F780"); wr(x"3AAAA0"); wr(x"355550");
    rxm_io_ok <= '1'; wr(x"35F780"); wr(x"3FFFF0"); wr(x"300000");
    wait for 1 us;
    report "DONE errors=" & integer'image(errors);
    std.env.stop;
  end process;
end;
