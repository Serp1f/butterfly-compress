`timescale 1ns/1ps

module tb_butterfly_compress;

    // 可以改成 4 或 8 进行测试
    localparam int NUM   = 8;
    localparam int WIDTH = 8;

    logic [NUM-1:0]            valid_in;
    logic [NUM-1:0][WIDTH-1:0] data_in;
    logic [NUM-1:0]            valid_out;
    logic [NUM-1:0][WIDTH-1:0] data_out;

    // 实例化 DUT
    butterfly_compress #(
        .NUM   (NUM),
        .WIDTH (WIDTH)
    ) dut (
        .valid_in  (valid_in),
        .data_in   (data_in),
        .valid_out (valid_out),
        .data_out  (data_out)
    );

    // Golden Model 参考模型
    task automatic check_one_case(
        input logic [NUM-1:0]            v_in,
        input logic [NUM-1:0][WIDTH-1:0] d_in
    );
        logic [NUM-1:0]            exp_v;
        logic [NUM-1:0][WIDTH-1:0] exp_d;
        int out_idx;

        exp_v   = '0;
        exp_d   = '0;
        out_idx = 0;

        for (int i = 0; i < NUM; i++) begin
            if (v_in[i]) begin
                exp_v[out_idx] = 1'b1;
                exp_d[out_idx] = d_in[i];
                out_idx++;
            end
        end

        valid_in = v_in;
        data_in  = d_in;
        #1; // 等待组合逻辑稳定

        if (valid_out !== exp_v || data_out !== exp_d) begin
            $display("[FAIL] valid_in = %b", v_in);
            $display("  exp_v = %b, got_v = %b", exp_v, valid_out);
            for (int i = 0; i < NUM; i++) begin
                if (data_out[i] !== exp_d[i]) begin
                    $display("  data[%0d]: exp = 0x%0h, got = 0x%0h", i, exp_d[i], data_out[i]);
                end
            end
            $fatal(1, "Simulation mismatch detected!");
        end
    endtask

    initial begin
        logic [NUM-1:0]            v;
        logic [NUM-1:0][WIDTH-1:0] d;

        $display("Starting butterfly_compress testbench (NUM=%0d, WIDTH=%0d)...", NUM, WIDTH);

        // 1. 全遍历所有 2^NUM 种 valid_in 组合（NUM=8 时共 256 种）
        for (int mask = 0; mask < (1 << NUM); mask++) begin
            v = mask[NUM-1:0];
            for (int i = 0; i < NUM; i++) begin
                // 用带下标特征的随机数据，便于排查顺序错误
                d[i] = (i * 8'h11) + $urandom_range(0, 15);
            end
            check_one_case(v, d);
        end

        $display("[PASS] All %0d valid_in combinations passed!", (1 << NUM));
        $finish;
    end

endmodule