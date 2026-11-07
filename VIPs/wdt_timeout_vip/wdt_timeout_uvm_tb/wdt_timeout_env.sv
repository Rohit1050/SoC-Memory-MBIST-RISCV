// =============================================================================
// wdt_timeout_env.sv — WDT Timeout VIP Environment
// =============================================================================
class wdt_timeout_env extends uvm_env;

  wdt_timeout_agent      agent;
  wdt_timeout_scoreboard sb;

  `uvm_component_utils(wdt_timeout_env)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    agent = wdt_timeout_agent     ::type_id::create("agent", this);
    sb    = wdt_timeout_scoreboard::type_id::create("sb",    this);
  endfunction

  function void connect_phase(uvm_phase phase);
    agent.ap.connect(sb.analysis_export);
  endfunction

endclass : wdt_timeout_env
