module p_rand; class k; rand int v; constraint c {v inside {[1:9]};} endclass k o=new;
  initial begin if(!o.randomize()) $display("RAND_FAIL"); $display("RAND %0d",o.v); $finish; end
endmodule
