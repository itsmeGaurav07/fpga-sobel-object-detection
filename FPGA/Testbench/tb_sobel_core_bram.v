
`timescale 1ns / 1ps

module tb_sobel_core_bram;

    parameter IMG_WIDTH  = 8;
    parameter IMG_HEIGHT = 8;
    parameter THRESHOLD  = 100;

    // DUT signals
    reg clk;
    reg rst;
    reg frame_start;
    reg [7:0] pixel_in;
    reg pixel_valid;

    wire [7:0] edge_out;
    wire edge_valid;

    // DUT instantiation
    sobel_core_bram #(
        .IMG_WIDTH(IMG_WIDTH),
        .IMG_HEIGHT(IMG_HEIGHT),
        .THRESHOLD(THRESHOLD)
    ) DUT (
        .clk(clk),
        .rst(rst),
        .frame_start(frame_start),
        .pixel_in(pixel_in),
        .pixel_valid(pixel_valid),
        .edge_out(edge_out),
        .edge_valid(edge_valid)
    );

    // 100 MHz clock
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // Input image
    reg [7:0] image [0:IMG_HEIGHT-1][0:IMG_WIDTH-1];

    // Scoreboard
    integer checked_count;
    integer detected_count;
    integer error_count;

    integer drive_row;
    integer drive_col;

    integer exp_row_pipe1;
    integer exp_col_pipe1;
    integer exp_row_pipe2;
    integer exp_col_pipe2;
    integer exp_row_pipe3;
    integer exp_col_pipe3;

    reg exp_valid_pipe1;
    reg exp_valid_pipe2;
    reg exp_valid_pipe3;

    reg monitor_enable;

    reg expected_valid;
    reg [7:0] expected_pixel;

    // ----------------------------------------------------
    // SOFTWARE REFERENCE MODEL
    // ----------------------------------------------------

    function [7:0] reference_edge;
        input integer rr;
        input integer cc;

        integer gx;
        integer gy;
        integer magnitude;

        begin
            if ((rr < 2) || (cc < 2)) begin
                reference_edge = 8'h00;
            end
            else begin

                // Sobel Gx
                gx =
                    (image[rr-2][cc]
                    + 2*image[rr-1][cc]
                    + image[rr][cc])
                    -
                    (image[rr-2][cc-2]
                    + 2*image[rr-1][cc-2]
                    + image[rr][cc-2]);

                // Sobel Gy
                gy =
                    (image[rr][cc-2]
                    + 2*image[rr][cc-1]
                    + image[rr][cc])
                    -
                    (image[rr-2][cc-2]
                    + 2*image[rr-2][cc-1]
                    + image[rr-2][cc]);

                // Gradient magnitude
                magnitude =
                    ((gx < 0) ? -gx : gx)
                    +
                    ((gy < 0) ? -gy : gy);

                if (magnitude >= THRESHOLD)
                    reference_edge = 8'hFF;
                else
                    reference_edge = 8'h00;
            end
        end
    endfunction

    // ----------------------------------------------------
    // OUTPUT SCOREBOARD
    // ----------------------------------------------------

    always @(posedge clk) begin
        #1;

        if (monitor_enable) begin

            if (exp_valid_pipe3) begin

                expected_valid =
                    (exp_row_pipe3 >= 2) &&
                    (exp_col_pipe3 >= 2);

                // Check edge_valid
                if (edge_valid !== expected_valid) begin

                    $display(
                        "ERROR: VALID MISMATCH row=%0d col=%0d expected=%b actual=%b",
                        exp_row_pipe3,
                        exp_col_pipe3,
                        expected_valid,
                        edge_valid
                    );

                    error_count = error_count + 1;
                end

                // Check valid pixels
                if (expected_valid) begin

                    checked_count = checked_count + 1;

                    expected_pixel =
                        reference_edge(
                            exp_row_pipe3,
                            exp_col_pipe3
                        );

                    if (edge_out !== expected_pixel) begin

                        $display(
                            "ERROR: PIXEL MISMATCH row=%0d col=%0d expected=%h actual=%h",
                            exp_row_pipe3,
                            exp_col_pipe3,
                            expected_pixel,
                            edge_out
                        );

                        error_count = error_count + 1;
                    end

                    if (edge_out == 8'hFF)
                        detected_count = detected_count + 1;

                end
                else begin

                    if (edge_out !== 8'h00) begin

                        $display(
                            "ERROR: BORDER PIXEL ERROR row=%0d col=%0d",
                            exp_row_pipe3,
                            exp_col_pipe3
                        );

                        error_count = error_count + 1;
                    end

                end

            end
            else begin

                if (edge_valid !== 1'b0) begin

                    $display("ERROR: UNEXPECTED EDGE VALID");
                    error_count = error_count + 1;

                end

            end

            // Shift expected pipeline information
            exp_valid_pipe3 = exp_valid_pipe2;
            exp_row_pipe3 = exp_row_pipe2;
            exp_col_pipe3 = exp_col_pipe2;

            exp_valid_pipe2 = exp_valid_pipe1;
            exp_row_pipe2 = exp_row_pipe1;
            exp_col_pipe2 = exp_col_pipe1;

            exp_valid_pipe1 = pixel_valid;
            exp_row_pipe1 = drive_row;
            exp_col_pipe1 = drive_col;

        end
    end

    // ----------------------------------------------------
    // TEST TASK
    // ----------------------------------------------------

    task run_test;

        input integer pattern;
        input integer expected_edges;

        integer r;
        integer c;

        begin

            // Generate image
            for (r = 0; r < IMG_HEIGHT; r = r + 1) begin

                for (c = 0; c < IMG_WIDTH; c = c + 1) begin

                    case (pattern)

                        // Constant image
                        0: image[r][c] = 8'd32;

                        // Vertical edge
                        1: begin
                            if (c >= IMG_WIDTH/2)
                                image[r][c] = 8'd255;
                            else
                                image[r][c] = 8'd0;
                        end

                        // Horizontal edge
                        2: begin
                            if (r >= IMG_HEIGHT/2)
                                image[r][c] = 8'd255;
                            else
                                image[r][c] = 8'd0;
                        end

                        default:
                            image[r][c] = 8'd0;

                    endcase

                end
            end

            // Reset scoreboard
            checked_count = 0;
            detected_count = 0;
            error_count = 0;

            exp_valid_pipe1 = 0;
            exp_valid_pipe2 = 0;
            exp_valid_pipe3 = 0;

            // Start streaming
            @(negedge clk);

            monitor_enable = 1'b1;

            pixel_valid = 1'b0;
            frame_start = 1'b0;

            case (pattern)
                0: $display("\nTEST: CONSTANT IMAGE");
                1: $display("\nTEST: VERTICAL EDGE");
                2: $display("\nTEST: HORIZONTAL EDGE");
            endcase

            // Send pixels
            for (r = 0; r < IMG_HEIGHT; r = r + 1) begin

                for (c = 0; c < IMG_WIDTH; c = c + 1) begin

                    @(negedge clk);

                    pixel_in = image[r][c];
                    pixel_valid = 1'b1;

                    frame_start = (r == 0 && c == 0);

                    drive_row = r;
                    drive_col = c;

                end
            end

            // Stop input and flush pipeline
            @(negedge clk);

            pixel_valid = 1'b0;
            frame_start = 1'b0;
            pixel_in = 8'd0;

            repeat (3)
                @(negedge clk);

            monitor_enable = 1'b0;

            // Results
            $display("----------------------------------------");
            $display("Valid pixels checked : %0d", checked_count);
            $display("Detected edge pixels : %0d", detected_count);
            $display("Expected edge pixels : %0d", expected_edges);
            $display("Total errors         : %0d", error_count);

            if (
                checked_count == 36 &&
                detected_count == expected_edges &&
                error_count == 0
            )
                $display("BRAM TEST RESULT: PASS");
            else
                $display("BRAM TEST RESULT: FAIL");

            $display("----------------------------------------");

        end
    endtask

    // ----------------------------------------------------
    // MAIN TEST SEQUENCE
    // ----------------------------------------------------

    initial begin

        rst = 1'b1;

        frame_start = 1'b0;
        pixel_in = 0;
        pixel_valid = 0;

        drive_row = 0;
        drive_col = 0;

        exp_row_pipe1 = 0;
        exp_col_pipe1 = 0;
        exp_row_pipe2 = 0;
        exp_col_pipe2 = 0;
        exp_row_pipe3 = 0;
        exp_col_pipe3 = 0;

        exp_valid_pipe1 = 0;
        exp_valid_pipe2 = 0;
        exp_valid_pipe3 = 0;

        monitor_enable = 0;

        checked_count = 0;
        detected_count = 0;
        error_count = 0;

        // Reset
        repeat (5)
            @(negedge clk);

        rst = 1'b0;

        repeat (2)
            @(negedge clk);

        $display("\n");
        $display("***************************************");
        $display(" BRAM SOBEL CONTINUOUS STREAM TEST");
        $display("***************************************");

        // Test 1: Constant image
        run_test(0, 0);

        // Test 2: Vertical edge
        run_test(1, 12);

        // Test 3: Horizontal edge
        run_test(2, 12);

        $display("\n");
        $display("***************************************");
        $display(" FINAL BRAM VERIFICATION REPORT");
        $display("***************************************");

        $display("Expected valid pixels per image: 36");
        $display("Expected edge counts: 0, 12, 12");

        $display("***************************************");

        $finish;

    end

endmodule
