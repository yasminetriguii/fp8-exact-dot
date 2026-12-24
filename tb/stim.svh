// Packet generators. Four profiles, each adding one idea to the previous one:
//   P0 uniform    : uniform bytes, no gaps or stalls
//   P1 handshake  : P0 + input gaps, output back-pressure, mid-packet resets
//   P2 rationed   : P1 but NaN/Inf codes kept to about 0.1% of operands
//   P3 structured : P2 + max-magnitude runs, cancellation, rounding ties, subnormals, specials
  string prof_name [4] = '{"uniform", "handshake", "rationed", "structured"};

  function automatic int pct(); pct = $urandom_range(99, 0); endfunction

  function automatic bit [7:0] rnd_code(input bit f, input bit ration);
    bit [7:0] x;
    x = $urandom;
    if (ration && $urandom_range(999, 0) != 0)
      while (kind_tab[f][x] != K_FIN) x = $urandom;
    return x;
  endfunction

  function automatic bit [31:0] rnd_word(input bit f, input bit ration);
    for (int i = 0; i < 4; i++) rnd_word[8*i +: 8] = rnd_code(f, ration);
  endfunction

  // code for 2^e, clamped to the format's range
  function automatic bit [7:0] pow2_code(input bit f, input int e);
    int x;
    x = e;
    if (f) begin
      if (x > 15)  x = 15;
      if (x < -16) x = -16;
      if (x >= -14) return {1'b0, 5'(x + 15), 2'b00};
      return (x == -15) ? 8'h02 : 8'h01;
    end
    if (x > 8)  x = 8;
    if (x < -9) x = -9;
    if (x >= -6) return {1'b0, 4'(x + 7), 3'b000};
    return (x == -7) ? 8'h04 : (x == -8) ? 8'h02 : 8'h01;
  endfunction

  task automatic lane_pow(input bit f, input int lane, input int e, input bit neg,
                          inout bit [31:0] a, inout bit [31:0] b);
    int ea;
    bit [7:0] ca;
    ea = (e >= 0) ? (e + 1) / 2 : -((-e) / 2);
    ca = pow2_code(f, ea);
    ca[7] = neg;
    a[8*lane +: 8] = ca;
    b[8*lane +: 8] = pow2_code(f, e - ea);
  endtask

  bit [31:0] sa [64], sb [64];

  task automatic send_packet(input int prof);
    bit f, neg;
    bit [31:0] a, b;
    int len, kind, h, spot;
    f = $urandom;
    if (prof < 3) kind = 0;
    else begin
      h = pct();
      kind = (h < 40) ? 0 : (h < 55) ? 1 : (h < 70) ? 2 : (h < 85) ? 3 : (h < 95) ? 4 : 5;
    end
    len = $urandom_range(16, 1);
    if (prof > 0 && $urandom_range(49, 0) == 0) begin      // abandon a packet with a reset
      repeat ($urandom_range(4, 1)) send_beat(f, 0, rnd_word(f, prof > 1), rnd_word(f, prof > 1));
      do_reset();
    end
    case (kind)
      0: for (int n = 0; n < len; n++) send_beat(f, n == len-1, rnd_word(f, prof > 1), rnd_word(f, prof > 1));
      1: begin                                             // same-sign maximum run
        len = $urandom_range(64, 1); neg = $urandom;
        a = f ? 32'h7B7B7B7B : 32'h7E7E7E7E;
        for (int n = 0; n < len; n++) send_beat(f, n == len-1, neg ? (a | 32'h80808080) : a, a);
      end
      2: begin                                             // exact cancellation, one survivor
        len = $urandom_range(8, 1);
        for (int n = 0; n < len; n++) begin sa[n] = rnd_word(f, 1); sb[n] = rnd_word(f, 1); send_beat(f, 0, sa[n], sb[n]); end
        for (int n = len-1; n >= 0; n--) send_beat(f, 0, sa[n] ^ 32'h80808080, sb[n]);
        send_beat(f, 1, {24'd0, rnd_code(f, 1)}, {24'd0, rnd_code(f, 1)});
      end
      3: begin                                             // halfway and near-halfway sums
        h = f ? $urandom_range(30, 0) - 8 : $urandom_range(16, 6);
        neg = $urandom; a = 0; b = 0;
        lane_pow(f, 0, h, neg, a, b);
        lane_pow(f, 1, h - 24, neg ^ (pct() < 30), a, b);
        if (pct() < 50) lane_pow(f, 2, h - 23, neg, a, b);
        if (pct() < 40) lane_pow(f, 3, f ? -32 : -18, $urandom, a, b);
        send_beat(f, 1, a, b);
      end
      4: begin                                             // subnormal-heavy
        len = $urandom_range(6, 1);
        for (int n = 0; n < len; n++) begin
          a = $urandom & (f ? 32'h83838383 : 32'h87878787);
          send_beat(f, n == len-1, a, rnd_word(f, 1));
        end
      end
      default: begin                                       // one or two specials in finite traffic
        len = $urandom_range(6, 1); spot = $urandom_range(len-1, 0);
        for (int n = 0; n < len; n++) begin
          a = rnd_word(f, 1); b = rnd_word(f, 1);
          if (n == spot) begin
            a[7:0] = f ? {1'($urandom), 5'h1F, (pct() < 70) ? 2'b00 : 2'b01} : {1'($urandom), 7'h7F};
            if (pct() < 30) b[7:0] = 8'h00;
            if (f && pct() < 30) begin a[15:8] = 8'h7C ^ {1'($urandom), 7'd0}; b[15:8] = 8'h3C; end
          end
          send_beat(f, n == len-1, a, b);
        end
      end
    endcase
  endtask
