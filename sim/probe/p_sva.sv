module p_sva; logic c=0,a=0,b=0; always #5 c=~c;
  ap: assert property (@(posedge c) a |-> ##1 b) else $display("SVA_FIRED t=%0t",$time);
  initial begin #12 a=1; #10 a=0; #30 $finish; end
endmodule
