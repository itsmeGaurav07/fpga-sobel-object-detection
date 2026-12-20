
`timescale 1ns / 1ps

module sobel_core_bram #(
    parameter IMG_WIDTH  = 640,
    parameter IMG_HEIGHT = 480,
    parameter THRESHOLD  = 100
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       frame_start,
    input  wire [7:0] pixel_in,
    input  wire       pixel_valid,

    output reg  [7:0] edge_out,
    output reg        edge_valid
);

    // ----------------------------------------------------
    // ADDRESS WIDTHS
    // ----------------------------------------------------

    localparam COL_BITS =
        (IMG_WIDTH <= 1) ? 1 : $clog2(IMG_WIDTH);

    localparam ROW_BITS =
        (IMG_HEIGHT <= 1) ? 1 : $clog2(IMG_HEIGHT);

    // ----------------------------------------------------
    // DUAL BRAM LINE BUFFERS
    // ----------------------------------------------------

    (* ram_style = "block" *)
    reg [7:0] linebuf1 [0:IMG_WIDTH-1];

    (* ram_style = "block" *)
    reg [7:0] linebuf2 [0:IMG_WIDTH-1];

    reg [7:0] line1_read;
    reg [7:0] line2_read;

    // ----------------------------------------------------
    // INPUT COORDINATES
    // ----------------------------------------------------

    reg [ROW_BITS-1:0] row_count;
    reg [COL_BITS-1:0] col_count;

    wire [ROW_BITS-1:0] row_in =
        frame_start ? {ROW_BITS{1'b0}} : row_count;

    wire [COL_BITS-1:0] col_in =
        frame_start ? {COL_BITS{1'b0}} : col_count;

    // ----------------------------------------------------
    // BRAM 1: SYNCHRONOUS READ + CURRENT PIXEL WRITE
    // ----------------------------------------------------

    always @(posedge clk) begin
        if (rst) begin
            line1_read <= 8'd0;
        end
        else if (pixel_valid) begin
            line1_read <= linebuf1[col_in];
            linebuf1[col_in] <= pixel_in;
        end
    end

    // ----------------------------------------------------
    // PIPELINE STAGE A: PIXEL AND COORDINATES
    // ----------------------------------------------------

    reg [7:0] pixel_d;
    reg [ROW_BITS-1:0] row_d;
    reg [COL_BITS-1:0] col_d;
    reg valid_d;

    always @(posedge clk) begin
        if (rst) begin
            pixel_d   <= 8'd0;
            row_d     <= 0;
            col_d     <= 0;
            valid_d   <= 1'b0;
            row_count <= 0;
            col_count <= 0;
        end
        else begin

            valid_d <= pixel_valid;

            if (frame_start && !pixel_valid) begin
                row_count <= 0;
                col_count <= 0;
            end

            if (pixel_valid) begin

                pixel_d <= pixel_in;
                row_d   <= row_in;
                col_d   <= col_in;

                if (col_in == IMG_WIDTH-1) begin

                    col_count <= 0;

                    if (row_in == IMG_HEIGHT-1)
                        row_count <= 0;
                    else
                        row_count <= row_in + 1'b1;

                end
                else begin

                    row_count <= row_in;
                    col_count <= col_in + 1'b1;

                end
            end
        end
    end

    // ----------------------------------------------------
    // BRAM 2: SYNCHRONOUS READ + DELAYED WRITE
    // ----------------------------------------------------

    always @(posedge clk) begin

        if (rst) begin
            line2_read <= 8'd0;
        end
        else begin

            if (pixel_valid)
                line2_read <= linebuf2[col_in];

            if (valid_d)
                linebuf2[col_d] <= line1_read;

        end
    end

    // ----------------------------------------------------
    // 3x3 WINDOW HISTORY
    // ----------------------------------------------------

    reg [7:0] top_prev2;
    reg [7:0] top_prev1;

    reg [7:0] mid_prev2;
    reg [7:0] mid_prev1;

    reg [7:0] bot_prev2;
    reg [7:0] bot_prev1;

    wire [7:0] top_right = line2_read;
    wire [7:0] mid_right = line1_read;
    wire [7:0] bot_right = pixel_d;

    // ----------------------------------------------------
    // SOBEL ARITHMETIC
    // ----------------------------------------------------

    wire [10:0] gx_positive =
          {3'b000, top_right}
        + {2'b00, mid_right, 1'b0}
        + {3'b000, bot_right};

    wire [10:0] gx_negative =
          {3'b000, top_prev2}
        + {2'b00, mid_prev2, 1'b0}
        + {3'b000, bot_prev2};

    wire [10:0] gy_positive =
          {3'b000, bot_prev2}
        + {2'b00, bot_prev1, 1'b0}
        + {3'b000, bot_right};

    wire [10:0] gy_negative =
          {3'b000, top_prev2}
        + {2'b00, top_prev1, 1'b0}
        + {3'b000, top_right};

    // ----------------------------------------------------
    // ARITHMETIC STAGE 1: REGISTER WEIGHTED SUMS
    // ----------------------------------------------------

    reg [10:0] gx_positive_s1;
    reg [10:0] gx_negative_s1;
    reg [10:0] gy_positive_s1;
    reg [10:0] gy_negative_s1;

    reg sum_valid;
    reg [ROW_BITS-1:0] sum_row;
    reg [COL_BITS-1:0] sum_col;

    // ----------------------------------------------------
    // ARITHMETIC STAGE 2: SIGNED GRADIENTS
    // ----------------------------------------------------

    reg signed [11:0] gx_s2;
    reg signed [11:0] gy_s2;

    reg grad_valid;
    reg [ROW_BITS-1:0] grad_row;
    reg [COL_BITS-1:0] grad_col;

    wire [11:0] abs_gx_s2 =
        gx_s2[11] ? -gx_s2 : gx_s2;

    wire [11:0] abs_gy_s2 =
        gy_s2[11] ? -gy_s2 : gy_s2;

    wire [12:0] gradient_s2 =
        {1'b0, abs_gx_s2} + {1'b0, abs_gy_s2};

    // ----------------------------------------------------
    // ARITHMETIC STAGE 1 + WINDOW HISTORY UPDATE
    // ----------------------------------------------------

    always @(posedge clk) begin

        if (rst) begin

            top_prev2 <= 0;
            top_prev1 <= 0;

            mid_prev2 <= 0;
            mid_prev1 <= 0;

            bot_prev2 <= 0;
            bot_prev1 <= 0;

            gx_positive_s1 <= 0;
            gx_negative_s1 <= 0;
            gy_positive_s1 <= 0;
            gy_negative_s1 <= 0;

            sum_valid <= 1'b0;
            sum_row   <= 0;
            sum_col   <= 0;

        end
        else begin

            sum_valid <= valid_d;

            if (valid_d) begin

                gx_positive_s1 <= gx_positive;
                gx_negative_s1 <= gx_negative;
                gy_positive_s1 <= gy_positive;
                gy_negative_s1 <= gy_negative;

                sum_row <= row_d;
                sum_col <= col_d;

                if (col_d == 0) begin

                    top_prev2 <= 0;
                    top_prev1 <= top_right;

                    mid_prev2 <= 0;
                    mid_prev1 <= mid_right;

                    bot_prev2 <= 0;
                    bot_prev1 <= bot_right;

                end
                else begin

                    top_prev2 <= top_prev1;
                    top_prev1 <= top_right;

                    mid_prev2 <= mid_prev1;
                    mid_prev1 <= mid_right;

                    bot_prev2 <= bot_prev1;
                    bot_prev1 <= bot_right;

                end
            end
        end
    end

    // ----------------------------------------------------
    // ARITHMETIC STAGE 2: SIGNED SUBTRACTION
    // ----------------------------------------------------

    always @(posedge clk) begin

        if (rst) begin

            gx_s2 <= 0;
            gy_s2 <= 0;

            grad_valid <= 1'b0;
            grad_row   <= 0;
            grad_col   <= 0;

        end
        else begin

            grad_valid <= sum_valid;

            if (sum_valid) begin

                gx_s2 <=
                    $signed({1'b0, gx_positive_s1})
                    - $signed({1'b0, gx_negative_s1});

                gy_s2 <=
                    $signed({1'b0, gy_positive_s1})
                    - $signed({1'b0, gy_negative_s1});

                grad_row <= sum_row;
                grad_col <= sum_col;

            end
        end
    end

    // ----------------------------------------------------
    // ARITHMETIC STAGE 3: MAGNITUDE + THRESHOLD
    // ----------------------------------------------------

    always @(posedge clk) begin

        if (rst) begin

            edge_out   <= 8'h00;
            edge_valid <= 1'b0;

        end
        else begin

            edge_valid <=
                grad_valid &&
                (grad_row >= 2) &&
                (grad_col >= 2);

            edge_out <= 8'h00;

            if (
                grad_valid &&
                (grad_row >= 2) &&
                (grad_col >= 2) &&
                (gradient_s2 >= THRESHOLD)
            ) begin
                edge_out <= 8'hFF;
            end
        end
    end

endmodule
