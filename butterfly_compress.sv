//==============================================================================
// 模块名称 : butterfly_compress
// 功能描述 : 参数化逆蝶形压缩网络（Inverse Butterfly Compress Network）
//            将 valid_in == 1 的有效通道及其对应的 data_in 保序压缩到低位输出。
//            无有效信号的通道在输出高位填 0（valid_out = 0, data_out = 0）。
//
// 核心原理 : 逐级按二进制目标地址分奇偶。
//            第 s 级（s = 0 .. $clog2(NUM)-1）的 2x2 开关跨度为 2^s，
//            且在每个子组内部，开关控制信号 ctrl 由子组内“前置无效位 (~valid)”
//            的异或前缀（Prefix XOR）决定：
//                ctrl_k = ^ (~valid_stage[even_idx .. 0_in_subgroup])
//            valid 与 data 同步穿过 2x2 交换开关，自然保持相对顺序并完成压缩。
//
// 参数约束 : NUM 必须为 2 的幂次（例如 2, 4, 8, 16, 32...），WIDTH >= 1。
//==============================================================================

module butterfly_compress #(
    parameter int NUM   = 4,   // 通道数量，必须为 2 的幂次
    parameter int WIDTH = 8    // 每个通道的数据位宽
) (
    input  logic [NUM-1:0]            valid_in,
    input  logic [NUM-1:0][WIDTH-1:0] data_in,
    output logic [NUM-1:0]            valid_out,
    output logic [NUM-1:0][WIDTH-1:0] data_out
);

    localparam int STAGE = $clog2(NUM);

    // 每一级的中间 valid / data（stage 0 为输入，stage STAGE 为输出）
    logic [STAGE:0][NUM-1:0]            valid_stage;
    logic [STAGE:0][NUM-1:0][WIDTH-1:0] data_stage;

    // 便于 generate 循环书写：输入级先做无效位数据清零
    always_comb begin
        valid_stage[0] = valid_in;
        for (int i = 0; i < NUM; i = i + 1) begin
            data_stage[0][i] = data_in[i] & {WIDTH{valid_in[i]}};
        end
    end

    // 以 NUM = 8 为例：
    // stage              0          1          2
    //                  (0,1)      (0,2)      (0,4)
    //                  (2,3)      (4,6)      (1,5)
    //                  (4,5)      (1,3)      (2,6)
    //                  (6,7)      (5,7)      (3,7)
    // -------------------------------------------------
    // 进位链组个数     1 (2^0)    2 (2^1)    4 (2^2)
    // 每组内递增       2 (2^1)    4 (2^2)    8 (NA)
    // 每组交换对个数   4 (2^2)    2 (2^1)    1 (2^0)
    // 每交换对递增     1 (2^0)    2 (2^1)    4 (2^2)

    generate
        // 分级
        for (genvar i = 0; i < STAGE; i = i + 1) begin : gen_stage
            // 本级所有异或链的控制信号：[链编号 j][链内开关编号 k]
            logic [(1 << i) - 1 : 0][(1 << (STAGE - 1 - i)) - 1 : 0] ctrl;

            // 分组计算每条异或进位链的控制信号
            for (genvar j = 0; j < (1 << i); j = j + 1) begin : gen_chain
                always_comb begin
                    ctrl[j][0] = ~valid_stage[i][j];
                    for (int k = 1; k < (1 << (STAGE - 1 - i)); k = k + 1) begin
                        ctrl[j][k] = ctrl[j][k-1]
                                   ^ (~valid_stage[i][j + ((k - 1) << (i + 1)) + (1 << i)])
                                   ^ (~valid_stage[i][j + (k << (i + 1))]);
                    end
                end
            end

            // 本级只用一个 always_comb 统一驱动 valid_stage[i+1] 与 data_stage[i+1]，
            // 彻底避免 vopt-7033 多进程驱动同一 packed 数组的报错
            always_comb begin
                for (int j = 0; j < (1 << i); j = j + 1) begin
                    for (int k = 0; k < (1 << (STAGE - 1 - i)); k = k + 1) begin
                        int idx_a;
                        int idx_b;
                        idx_a = j + (k << (i + 1));
                        idx_b = idx_a + (1 << i);

                        valid_stage[i+1][idx_a] = ctrl[j][k] ? valid_stage[i][idx_b] : valid_stage[i][idx_a];
                        valid_stage[i+1][idx_b] = ctrl[j][k] ? valid_stage[i][idx_a] : valid_stage[i][idx_b];
                        data_stage[i+1][idx_a]  = ctrl[j][k] ? data_stage[i][idx_b]  : data_stage[i][idx_a];
                        data_stage[i+1][idx_b]  = ctrl[j][k] ? data_stage[i][idx_a]  : data_stage[i][idx_b];
                    end
                end
            end
        end
    endgenerate

    always_comb begin
        valid_out = valid_stage[STAGE];
        for (int i = 0; i < NUM; i = i + 1) begin
            data_out[i] = data_stage[STAGE][i];
        end
    end

endmodule