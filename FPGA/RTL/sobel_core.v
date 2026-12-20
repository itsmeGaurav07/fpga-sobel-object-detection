
`timescale 1ns / 1ps

module sobel_core #(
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

    // ================================================
    // 1. IMAGE POSITION COUNTERS
    // ================================================

    reg [10:0] row_count;
    reg [10:0] col_count;

    // ================================================
    // 2. TWO LINE BUFFERS
    // ================================================

    reg [7:0] line_buffer_1 [0:IMG_WIDTH-1];
    reg [7:0] line_buffer_2 [0:IMG_WIDTH-1];

    wire [7:0] middle_pixel;
    wire [7:0] top_pixel;

    assign middle_pixel = line_buffer_1[col_count];
    assign top_pixel    = line_buffer_2[col_count];

    // ================================================
    // 3. HORIZONTAL PIXEL HISTORY
    // ================================================

    reg [7:0] top_prev1, top_prev2;
    reg [7:0] mid_prev1, mid_prev2;
    reg [7:0] bot_prev1, bot_prev2;

    // ================================================
    // 4. 3x3 WINDOW
    // ================================================

    wire [7:0] p00 = top_prev2;
    wire [7:0] p01 = top_prev1;
    wire [7:0] p02 = top_pixel;

    wire [7:0] p10 = mid_prev2;
    wire [7:0] p11 = mid_prev1;
    wire [7:0] p12 = middle_pixel;

    wire [7:0] p20 = bot_prev2;
    wire [7:0] p21 = bot_prev1;
    wire [7:0] p22 = pixel_in;

    // ================================================
    // 5. SOBEL Gx
    // ================================================

    wire signed [11:0] gx;

    assign gx =
        -$signed({4'b0000, p00})
        + $signed({4'b0000, p02})
        - $signed({3'b000, p10, 1'b0})
        + $signed({3'b000, p12, 1'b0})
        - $signed({4'b0000, p20})
        + $signed({4'b0000, p22});

    // ================================================
    // 6. SOBEL Gy
    // ================================================

    wire signed [11:0] gy;

    assign gy =
        -$signed({4'b0000, p00})
        - $signed({3'b000, p01, 1'b0})
        - $signed({4'b0000, p02})
        + $signed({4'b0000, p20})
        + $signed({3'b000, p21, 1'b0})
        + $signed({4'b0000, p22});

    // ================================================
    // 7. ABSOLUTE GRADIENT
    // ================================================

    wire [11:0] abs_gx;
    wire [11:0] abs_gy;

    assign abs_gx = gx[11] ? -gx : gx;
    assign abs_gy = gy[11] ? -gy : gy;

    // ================================================
    // 8. GRADIENT MAGNITUDE
    // ================================================

    wire [12:0] gradient;

    assign gradient =
        {1'b0, abs_gx} + {1'b0, abs_gy};

    // ================================================
    // 9. MAIN PROCESSING LOGIC
    // ================================================

    always @(posedge clk) begin

        if (rst) begin

            row_count <= 0;
            col_count <= 0;

            top_prev1 <= 0;
            top_prev2 <= 0;

            mid_prev1 <= 0;
            mid_prev2 <= 0;

            bot_prev1 <= 0;
            bot_prev2 <= 0;

            edge_out   <= 0;
            edge_valid <= 0;

        end

        else if (frame_start) begin

            row_count <= 0;
            col_count <= 0;

            top_prev1 <= 0;
            top_prev2 <= 0;

            mid_prev1 <= 0;
            mid_prev2 <= 0;

            bot_prev1 <= 0;
            bot_prev2 <= 0;

            edge_out   <= 0;
            edge_valid <= 0;

        end

        else begin

            edge_valid <= 0;

            if (pixel_valid) begin

                // ------------------------------------
                // UPDATE LINE BUFFERS
                // ------------------------------------

                line_buffer_2[col_count] <= middle_pixel;
                line_buffer_1[col_count] <= pixel_in;

                // ------------------------------------
                // UPDATE HORIZONTAL HISTORY
                // ------------------------------------

                if (col_count == 0) begin

                    top_prev2 <= 0;
                    top_prev1 <= top_pixel;

                    mid_prev2 <= 0;
                    mid_prev1 <= middle_pixel;

                    bot_prev2 <= 0;
                    bot_prev1 <= pixel_in;

                end

                else begin

                    top_prev2 <= top_prev1;
                    top_prev1 <= top_pixel;

                    mid_prev2 <= mid_prev1;
                    mid_prev1 <= middle_pixel;

                    bot_prev2 <= bot_prev1;
                    bot_prev1 <= pixel_in;

                end

                // ------------------------------------
                // EDGE OUTPUT
                // ------------------------------------

                if ((row_count >= 2) &&
                    (col_count >= 2)) begin

                    edge_valid <= 1'b1;

                    if (gradient >= THRESHOLD)
                        edge_out <= 8'hFF;
                    else
                        edge_out <= 8'h00;

                end

                else begin

                    edge_out <= 8'h00;

                end

                // ------------------------------------
                // UPDATE IMAGE COORDINATES
                // ------------------------------------

                if (col_count == IMG_WIDTH - 1) begin

                    col_count <= 0;

                    if (row_count == IMG_HEIGHT - 1)
                        row_count <= 0;

                    else
                        row_count <= row_count + 1'b1;

                end

                else begin

                    col_count <= col_count + 1'b1;

                end

            end

        end

    end

endmodule
