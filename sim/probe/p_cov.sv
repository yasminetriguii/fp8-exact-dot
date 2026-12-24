module p_cov; logic [1:0] x; covergroup cg; coverpoint x; endgroup cg g=new;
  initial begin x=1; g.sample(); $display("COV %f",g.get_coverage()); $finish; end
endmodule
