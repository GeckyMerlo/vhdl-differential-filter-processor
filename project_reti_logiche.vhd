-- progetto di:
-- Giacomo Merlo 10848938
-- Botond Meszaros 10874705

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity project_reti_logiche is
  port (
    i_clk      : in std_logic;
    i_rst      : in std_logic;
    i_start    : in std_logic;
    i_add      : in std_logic_vector(15 downto 0);
    o_done     : out std_logic;
    o_mem_addr : out std_logic_vector(15 downto 0);
    i_mem_data : in std_logic_vector(7 downto 0);
    o_mem_data : out std_logic_vector(7 downto 0);
    o_mem_we   : out std_logic;
    o_mem_en   : out std_logic
  );
end project_reti_logiche;

architecture Behavioral of project_reti_logiche is
  -- CONSTANTS:
  -- index of center of shift register
  constant shift_reg_offset : integer := 3;
  constant filter_0_offset  : integer := 3;
  constant filter_1_offset  : integer := 10;

  -- SIGNALS:
  -- (communcation between processes)
  -- assign each signal in only 1 process!

  -- FSM states
  type state is (idle_state, processing_state, done_state);
  signal current_state : state := idle_state;
  signal next_state    : state;

  -- external memory access states
  type mem_access_state is(read_state, read_delay_state, read_done_state, pipeline_stage1_state, pipeline_stage2_state, write_state);
  signal current_mem_access_state : mem_access_state := read_state;
  signal next_mem_access_state    : mem_access_state;

  -- memories
  type mem1 is array (0 to 16) of std_logic_vector(7 downto 0);
  type mem2 is array (0 to 6) of std_logic_vector(7 downto 0);
  signal my_mem1 : mem1 := (others => (others => '0'));
  signal my_mem2 : mem2 := (others => (others => '0'));

  -- i: [0; (17+k+shift_reg_offset)]
  signal i : integer := 0;
  -- signals increment for i at the end of mem_access
  signal increment : std_logic := '0';

  signal k             : integer   := 7;
  signal filter        : std_logic := '0';
  signal filter_offset : integer   := filter_0_offset;

  -- intermediate signals for pipelining
  signal pipeline_stage1_ready : std_logic := '0';
  signal pipeline_stage2_ready : std_logic := '0';
  -- signed! (complement 2)
  -- max 19 bits for accumulated results
  -- (use 19 bits for all accumulated results!)
  type signed19_array7 is array (0 to 6) of signed(18 downto 0);
  -- pipeline stage1 output
  signal stage1_out : signed19_array7     := (others => (others => '0'));
  signal stage2_out : signed(18 downto 0) := (others => '0');

  -- FUNCTIONS:

  -- implement shift_right_arithmetic (sra is not supported)
  -- (shift_right loses sign)
  -- high and low indexes guarantee reusability
  function shift_right_arithmetic(
    input  : signed;
    shifts : integer
  ) return signed is
    -- function variables
    variable msb    : std_logic           := input(input'high);
    variable result : signed(input'range) := input;
  begin
    -- shift right and reassign sign
    for i in 1 to shifts loop
      result := msb & result(result'high downto result'low + 1);
    end loop;
    return result;
  end;

  -- PROCESSES:
begin
  -- set current_state on clock
  -- signals: current_state
  state_setter : process (i_clk)
  begin
    if (i_rst = '1') then
      current_state <= idle_state;
      -- i_rst='0'
    elsif rising_edge(i_clk) then
      current_state <= next_state;
    end if;
  end process;

  -- set next_state, o_done
  -- signals: next_state, o_done
  state_transitions : process (i_clk)
  begin
    if rising_edge(i_clk) then
      -- default next_state
      -- must be overwritten for each case
      next_state <= idle_state;

      -- idle_state
      if current_state <= idle_state then
        o_done           <= '0';
        -- transition to processing_state
        if i_start = '1' then
          next_state <= processing_state;
        end if;

        -- done_state
        -- remain in done_state with o_done='1' until i_rst=1->0
      elsif current_state = done_state then
        -- transition to idle_state
        if i_start = '0' then
          o_done     <= '0';
          next_state <= idle_state;

          -- remain in done_state
        else
          o_done     <= '1';
          next_state <= done_state;
        end if;

        -- processing_state
      elsif current_state = processing_state then
        -- transition to done_state
        -- o_done='1' set in done_state to finish last processing cycle
        if i = (17 + k + shift_reg_offset) then
          next_state <= done_state;

          -- remain in processing_state
        else
          next_state <= processing_state;
        end if;
      end if;
    end if;
  end process;

  -- signals: i
  i_counter : process (i_clk)
  begin
    if rising_edge(i_clk) then
      if current_state = processing_state then
        -- i incremented at the end of mem_access cycle (increment='1')
        if increment = '1' then
          i <= i + 1;
        end if;
      else
        -- idle_state or done_state
        i <= 0;
      end if;
    end if;
  end process;

  -- signals: k
  k_calculator : process (i_clk)
  begin
    if rising_edge(i_clk) then
      if current_state = processing_state then
        -- set k
        if i = 2 then
          k <= to_integer(unsigned(my_mem1(0)) & unsigned(my_mem1(1)));
        end if;
      else
        -- idle_state or done_state
        -- k minimum 7
        k <= 7;
      end if;
    end if;
  end process;

  -- signals: filter, filter_offset
  filter_calculator : process (i_clk)
  begin
    if rising_edge(i_clk) then
      if current_state = processing_state then
        -- set filter
        if i = 3 then
          filter <= my_mem1(2)(0);
          if filter = '1' then
            filter_offset <= filter_1_offset;
          end if;
        end if;
      else
        -- idle_state or done_state
        filter        <= '0';
        filter_offset <= filter_0_offset;
      end if;
    end if;
  end process;

  -- my_mem1
  -- signals: my_mem1
  my_mem1_static_memory : process (i_clk)
  begin
    if rising_edge(i_clk) then
      if current_state = processing_state then
        -- read first 17 bytes
        -- assign when i_mem_data available
        if i       <= 16 and current_mem_access_state = read_done_state then
          my_mem1(i) <= i_mem_data;
        end if;
      else
        -- idle_state or done_state
        for m in 0 to 16 loop
          my_mem1(m) <= (others => '0');
        end loop;
      end if;
    end if;
  end process;

  -- my_mem2
  -- signals: my_mem2
  my_mem2_shift_register : process (i_clk)
  begin
    if rising_edge(i_clk) then
      if current_state = processing_state then
        -- read k words after first 17 bytes
        -- assign when i_mem_data available
        if i >= 17 and current_mem_access_state = read_done_state then
          -- shift cells
          for m in 5 downto 0 loop
            my_mem2(m) <= my_mem2(m + 1);
          end loop;
          -- read new word
          if i       <= (16 + k) then
            my_mem2(6) <= i_mem_data;
          else
            my_mem2(6) <= (others => '0');
          end if;
        end if;
      else
        -- idle_state or done_state
        for m in 0 to 6 loop
          my_mem2(m) <= (others => '0');
        end loop;
      end if;
    end if;
  end process;

  -- set current_mem_access_state on clock
  -- signals: current_mem_access_state
  mem_access_state_setter : process (i_clk)
  begin
    if rising_edge(i_clk) then
      if current_state = processing_state then
        current_mem_access_state <= next_mem_access_state;
      else
        -- idle_state or done_state
        current_mem_access_state <= read_state;
      end if;
    end if;
  end process;

  -- set next_mem_access_state before clock, increment
  -- (so that on clock it's ready for mem_access_state_setter)
  -- signals: next_mem_access_state, increment
  mem_access_state_transitions : process (current_state, current_mem_access_state)
    -- activated when FSM state or mem_access_state changes
  begin
    if current_state = processing_state then
      -- increment i at the end of cycle (read_done_state or writing_state)

      -- default next_mem_access_state, increment
      -- must be overwritten for each case
      next_mem_access_state <= read_state;
      increment             <= '0';

      -- read_state
      if current_mem_access_state = read_state then
        -- transition to read_delay_state
        next_mem_access_state <= read_delay_state;

        -- read_delay_state
      elsif current_mem_access_state = read_delay_state then
        -- transition to read_done_state
        next_mem_access_state <= read_done_state;

        -- read_done_state
      elsif current_mem_access_state = read_done_state then
        -- transition to pipeline_stage1_state if applicable
        if i >= (17 + shift_reg_offset) then
          next_mem_access_state <= pipeline_stage1_state;
          -- start new mem_access cycle
        else
          next_mem_access_state <= read_state;
          increment             <= '1';
        end if;

        -- pipeline_stage1_state
      elsif current_mem_access_state = pipeline_stage1_state then
        -- transition to pipeline_stage2_state
        next_mem_access_state <= pipeline_stage2_state;

        -- pipeline_stage2_state
      elsif current_mem_access_state = pipeline_stage2_state then
        -- transition to write_state
        next_mem_access_state <= write_state;

      elsif current_mem_access_state = write_state then
        -- start new mem_access cycle
        next_mem_access_state <= read_state;
        increment             <= '1';
      end if;
    else
      -- idle_state or done_state
      next_mem_access_state <= read_state;
    end if;
  end process;

  -- external memory access logic
  -- signals: o_mem_addr, o_mem_en, o_mem_we
  mem_access_logic : process (i_clk)
  begin
    if rising_edge(i_clk) then
      if current_state = processing_state then
        -- read_state (send read request)
        if current_mem_access_state = read_state then
          o_mem_addr <= std_logic_vector(unsigned(i_add) + TO_UNSIGNED(i, 16));
          o_mem_en   <= '1';
          o_mem_we   <= '0';

          -- read_delay_state (wait for i_mem_data)
        elsif current_mem_access_state = read_delay_state then
          o_mem_addr <= (others => '0');
          o_mem_en   <= '0';
          o_mem_we   <= '0';

          -- done_state changes nothing
          -- pipeline_stage1_state changes nothing
          -- pipeline_stage2_state changes nothing

          -- write_state (write result)
        elsif current_mem_access_state = write_state then
          o_mem_addr <= std_logic_vector(unsigned(i_add) + TO_UNSIGNED(i - shift_reg_offset + k, 16));
          o_mem_en   <= '1';
          o_mem_we   <= '1';
        end if;

      else
        -- idle_state or done_state
        o_mem_addr <= (others => '0');
        o_mem_en   <= '0';
        o_mem_we   <= '0';
      end if;
    end if;
  end process;

  -- pipelined function_logic stage1
  -- product
  -- signals: stage1_out, pipeline_stage1_ready
  function_logic_stage1 : process (i_clk)
    variable products_reg : signed19_array7;
  begin
    if rising_edge(i_clk) then
      -- processing logic
      if current_state = processing_state then
        -- calculation phase (read + write)
        if i >= (17 + shift_reg_offset) and i <= (16 + k + shift_reg_offset) then
          -- must resize all intermediate results
          -- calculate products (must resize to 19 bits)
          for m in 0 to 6 loop
            products_reg(m) := resize(signed(my_mem1(m + filter_offset)) * signed(my_mem2(m)), 19);
          end loop;

          stage1_out            <= products_reg;
          pipeline_stage1_ready <= '1';
        else
          stage1_out            <= (others => (others => '0'));
          pipeline_stage1_ready <= '0';
        end if;
      else
        -- done_state/idle_state
        stage1_out            <= (others => (others => '0'));
        pipeline_stage1_ready <= '0';
      end if;
    end if;
  end process;

  -- pipelined function_logic stage2
  -- sums
  -- signals: stage2_out, pipeline_stage2_ready
  function_logic_stage2 : process (i_clk)
    variable stage2_in : signed19_array7;
    variable sums_reg  : signed(18 downto 0);
  begin
    if rising_edge(i_clk) then
      if current_state = processing_state then
        -- calculation phase (read + write)
        if i >= (17 + shift_reg_offset) and i <= (16 + k + shift_reg_offset) and pipeline_stage1_ready = '1' then
          stage2_in := stage1_out;
          sums_reg  := (others => '0');

          for m in 0 to 6 loop
            sums_reg := sums_reg + stage2_in(m);
          end loop;

          stage2_out            <= sums_reg;
          pipeline_stage2_ready <= '1';
        else
          stage2_out            <= (others => '0');
          pipeline_stage2_ready <= '0';
        end if;
      else
        -- done_state/idle_state
        stage2_out            <= (others => '0');
        pipeline_stage2_ready <= '0';
      end if;
    end if;

  end process;

  -- pipelined function_logic stage3
  -- normalization (division) + clamping
  -- sets result in o_mem_data
  -- signals: o_mem_data
  function_logic_stage3 : process (i_clk)
    variable stage3_in : signed(18 downto 0);
    variable norm_calc : signed(18 downto 0);
    variable result    : signed(7 downto 0);
  begin
    if rising_edge(i_clk) then
      if current_state = processing_state then
        -- calculation phase (read + write)
        if i >= (17 + shift_reg_offset) and i <= (16 + k + shift_reg_offset) and pipeline_stage2_ready = '1' then
          stage3_in := stage2_out;
          -- normalize
          -- stage3_in < 0
          if stage3_in < TO_SIGNED(0, 19) then
            if filter = '1' then
              norm_calc := shift_right_arithmetic(stage3_in, 6) + shift_right_arithmetic(stage3_in, 10) + to_signed(2, 19);
            else
              norm_calc := shift_right_arithmetic(stage3_in, 4) + shift_right_arithmetic(stage3_in, 6) + shift_right_arithmetic(stage3_in, 8) + shift_right_arithmetic(stage3_in, 10) + to_signed(4, 19);
            end if;

            -- stage3_in >= 0
          else
            if filter = '1' then
              norm_calc := shift_right_arithmetic(stage3_in, 6) + shift_right_arithmetic(stage3_in, 10);
            else
              norm_calc := shift_right_arithmetic(stage3_in, 4) + shift_right_arithmetic(stage3_in, 6) + shift_right_arithmetic(stage3_in, 8) + shift_right_arithmetic(stage3_in, 10);
            end if;
          end if;

          -- adjust final result
          if to_integer(norm_calc) > 127 then
            result := to_signed(127, 8);
          elsif to_integer(norm_calc) < (-128) then
            result := to_signed(-128, 8);
          else
            -- resize truncates sign!
            -- use safe cast instead
            result := to_signed(to_integer(norm_calc), 8);
          end if;

          -- set output data
          o_mem_data <= std_logic_vector(result);
        end if;
      else
        -- idle_state or done_state
        o_mem_data <= (others => '0');
      end if;
    end if;
  end process;
end Behavioral;
