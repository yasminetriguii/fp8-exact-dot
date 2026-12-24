// Shared bench: clock, DUT hookup, driver, scoreboard, protocol monitor.
// Included inside each testbench module so the driver tasks see its signals.
  import fp8_ref_pkg::*;
  localparam int LANES = 4;
  logic clk = 0, rst_n = 0;
  logic in_valid = 0, in_last = 0, in_fmt = 0, out_ready = 1;
  logic [31:0] in_a = 0, in_b = 0;
  wire         in_ready, out_valid, out_inexact, out_overflow;
  wire  [31:0] out_data;
  always #5 clk = ~clk;

  int gap_pct = 0, stall_pct = 0;
  int errors = 0, checked = 0, pk_sent = 0, proto_err = 0, max_print = 10;
  int beats_in = 0, stall_cycles = 0;
  int cycle = 0, first_err_beat = -1;
  int rclass_hits [6];
  ref_acc mdl = new;

  typedef struct { bit [31:0] data; bit inexact; bit ovf; bit cmp_data; } exp_t;
  exp_t exp_q [$];

  always @(posedge clk) cycle <= cycle + 1;
  always @(posedge clk) out_ready <= ($urandom_range(99, 0) >= stall_pct);

  task automatic note_error(input string what);
    errors++;
    if (first_err_beat < 0) first_err_beat = beats_in;
    if (errors <= max_print) $display("  MISMATCH @%0t %s", $time, what);
  endtask

  // scoreboard + procedural protocol checks (this simulator edition ignores SVA)
  logic        pv = 0, pr = 1;
  logic [33:0] pd = 0;
  always @(posedge clk) if (rst_n) begin
    if (pv && !pr) begin
      stall_cycles++;
      if (!out_valid || {out_data, out_inexact, out_overflow} !== pd) begin
        proto_err++; note_error("output changed while stalled");
      end
    end
    if (out_valid && (^{out_data, out_inexact, out_overflow}) === 1'bx) begin
      proto_err++; note_error("X on valid output");
    end
    if (out_valid && out_ready) begin
      if (exp_q.size() == 0) note_error("result with no matching packet");
      else begin
        exp_t e;
        e = exp_q.pop_front();
        checked++;
        if ((e.cmp_data && (out_data !== e.data || out_inexact !== e.inexact)) || out_overflow !== e.ovf)
          note_error($sformatf("got %h i%b o%b, expected %h i%b o%b", out_data, out_inexact,
                               out_overflow, e.data, e.inexact, e.ovf));
      end
    end
    pv <= out_valid; pr <= out_ready; pd <= {out_data, out_inexact, out_overflow};
  end else begin pv <= 0; pr <= 1; end

  task automatic send_beat(input bit f, input bit last, input bit [31:0] a, input bit [31:0] b);
    exp_t e; int rc;
    while ($urandom_range(99, 0) < gap_pct) begin
      in_valid <= 0; in_last <= $urandom; in_fmt <= $urandom; in_a <= $urandom; in_b <= $urandom;
      @(posedge clk);
    end
    in_valid <= 1; in_last <= last; in_fmt <= f; in_a <= a; in_b <= b;
    do @(posedge clk); while (!in_ready);
    in_valid <= 0;
    beats_in++;
    for (int i = 0; i < LANES; i++) mdl.add(f, a[8*i +: 8], b[8*i +: 8]);
    mdl.end_beat();
    if (last) begin
      mdl.result(e.data, e.inexact, e.ovf, rc);
      e.cmp_data = !e.ovf;          // value is undefined once the range flag is up
      if (!mdl.nan && !mdl.pinf && !mdl.ninf) rclass_hits[rc]++;
      exp_q.push_back(e); pk_sent++;
      mdl.clear();
    end
  endtask

  task automatic drain();
    int guard_cnt = 0;
    in_valid <= 0;
    while (exp_q.size() != 0 && guard_cnt < 400) begin @(posedge clk); guard_cnt++; end
    repeat (8) @(posedge clk);
    if (exp_q.size() != 0) note_error($sformatf("%0d results never appeared", exp_q.size()));
  endtask

  task automatic do_reset();
    in_valid <= 0; rst_n <= 0;
    repeat (3) @(posedge clk);
    if (out_valid !== 1'b0) note_error("out_valid high in reset");
    exp_q.delete(); mdl.clear();
    rst_n <= 1;
    @(posedge clk);
  endtask
