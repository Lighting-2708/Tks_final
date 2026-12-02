module imem #(parameter MEMFILE = "memfile.dat")
           (input  logic [31:0] a,
            output logic [31:0] rd);

  logic [31:0] RAM[63:0];

  initial
      if (MEMFILE != "") $readmemh(MEMFILE, RAM, 0, 63);

  assign rd = RAM[a[31:2]];
endmodule
