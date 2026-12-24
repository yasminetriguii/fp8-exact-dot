package pk; int sel=0; endpackage
module p_base; int q[$]; real r; bit signed [127:0] w; logic y;
  always_comb y = (pk::sel==3);
  initial begin q.push_back(4); r=$sqrt(2.0)*$ln(3.0)*$cos(1.0); w=128'd1<<100; #1 pk::sel=3; #1;
    assert(y) else $display("NO_PKG_SENS");
    $display("BASE urandom=%0d r=%f w=%0h pkgsens=%b sr=%h",$urandom_range(9,1),r,w,y,$shortrealtobits(shortreal'(1.5))); $finish; end
endmodule
