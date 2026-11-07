// =============================================================================
// ecc_status_env.sv — ECC Status VIP Environment
// =============================================================================
class ecc_status_env extends uvm_env;

  ecc_status_agent      agent;
  ecc_status_scoreboard sb;

  `uvm_component_utils(ecc_status_env)

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    agent = ecc_status_agent     ::type_id::create("agent", this);
    sb    = ecc_status_scoreboard::type_id::create("sb",    this);
  endfunction

  function void connect_phase(uvm_phase phase);
    agent.ap.connect(sb.analysis_export);
  endfunction

endclass : ecc_status_env
