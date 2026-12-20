
`timescale 1ns / 1ps

module tb_sobel_core;

    // ================================================
    // TEST CONFIGURATION
    // ================================================

    parameter IMG_WIDTH  = 8;
    parameter IMG_HEIGHT = 8;
    parameter THRESHOLD  = 100;

    // ================================================
    // DUT INPUTS
    // ================================================

    reg clk;
    reg rst;
    reg frame_start;

    reg [7:0] pixel_in;
    reg pixel_valid;

    // ================================================
    // DUT OUTPUTS
    // ================================================

    wire [7:0] edge_out;
    wire edge_valid;

    // ================================================
    // IMAGE STORAGE
    // ================================================

    reg [7:0] image [0:IMG_HEIGHT-1][0:IMG_WIDTH-1];

    integer errors;
    integer valid_count;
    integer edge_count;

    integer r, c;
    integer mode;

    integer gx;
    integer gy;
    integer magnitude;
    integer expected_edge;

    integer i, j;

    // ================================================
    // DEVICE UNDER TEST
    // ================================================

    sobel_core #(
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

    // ================================================
    // CLOCK GENERATION
    // 100 MHz
    // ================================================

    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // ================================================
    // TASK 1: RESET DUT
    // ================================================

    task reset_dut;
    begin

        @(negedge clk);

        rst = 1;
        frame_start = 0;
        pixel_valid = 0;
        pixel_in = 0;

        repeat(3)
            @(negedge clk);

        rst = 0;

        @(negedge clk);

    end
    endtask

    // ================================================
    // TASK 2: GENERATE TEST IMAGE
    //
    // MODE 0 = CONSTANT IMAGE
    // MODE 1 = VERTICAL EDGE
    // MODE 2 = HORIZONTAL EDGE
    // ================================================

    task generate_image;
        input integer test_mode;

        integer x, y;

    begin

        for (y = 0; y < IMG_HEIGHT; y = y + 1) begin

            for (x = 0; x < IMG_WIDTH; x = x + 1) begin

                case(test_mode)

                    0: image[y][x] = 8'd50;

                    1: begin
                        if (x >= 4)
                            image[y][x] = 8'd255;
                        else
                            image[y][x] = 8'd0;
                    end

                    2: begin
                        if (y >= 4)
                            image[y][x] = 8'd255;
                        else
                            image[y][x] = 8'd0;
                    end

                    default:
                        image[y][x] = 8'd0;

                endcase

            end

        end

    end
    endtask

    // ================================================
    // TASK 3: CALCULATE EXPECTED SOBEL OUTPUT
    // ================================================

    task calculate_expected;
        input integer y;
        input integer x;

    begin

        gx = 0;
        gy = 0;
        magnitude = 0;
        expected_edge = 0;

        if ((y >= 2) && (x >= 2)) begin

            // Gx calculation

            gx =
                -image[y-2][x-2]
                +image[y-2][x]
                -2*image[y-1][x-2]
                +2*image[y-1][x]
                -image[y][x-2]
                +image[y][x];

            // Gy calculation

            gy =
                -image[y-2][x-2]
                -2*image[y-2][x-1]
                -image[y-2][x]
                +image[y][x-2]
                +2*image[y][x-1]
                +image[y][x];

            // L1 gradient magnitude

            if (gx < 0)
                gx = -gx;

            if (gy < 0)
                gy = -gy;

            magnitude = gx + gy;

            if (magnitude >= THRESHOLD)
                expected_edge = 255;
            else
                expected_edge = 0;

        end

    end
    endtask

    // ================================================
    // TASK 4: SEND FRAME AND VERIFY OUTPUT
    // ================================================

    task run_test;
        input integer test_mode;
        input [200*8:1] test_name;

    begin

        $display("");
        $display("======================================");
        $display("TEST: %0s", test_name);
        $display("======================================");

        generate_image(test_mode);

        valid_count = 0;
        edge_count = 0;

        // Start a new frame

        @(negedge clk);

        frame_start = 1;
        pixel_valid = 0;

        @(negedge clk);

        frame_start = 0;

        // Send pixels in raster-scan order

        for (r = 0; r < IMG_HEIGHT; r = r + 1) begin

            for (c = 0; c < IMG_WIDTH; c = c + 1) begin

                @(negedge clk);

                pixel_in = image[r][c];
                pixel_valid = 1;

                @(posedge clk);

                #1;

                calculate_expected(r, c);

                if ((r >= 2) && (c >= 2)) begin

                    valid_count = valid_count + 1;

                    if (edge_valid !== 1'b1) begin

                        errors = errors + 1;

                        $display(
                            "ERROR: Missing valid at row=%0d col=%0d",
                            r, c
                        );

                    end

                    if (edge_out !== expected_edge[7:0]) begin

                        errors = errors + 1;

                        $display(
                            "ERROR: row=%0d col=%0d expected=%0d actual=%0d",
                            r, c, expected_edge, edge_out
                        );

                    end

                    if (edge_out == 8'hFF)
                        edge_count = edge_count + 1;

                end

                else begin

                    if (edge_valid !== 1'b0) begin

                        errors = errors + 1;

                        $display(
                            "ERROR: Unexpected valid at row=%0d col=%0d",
                            r, c
                        );

                    end

                end

            end

        end

        @(negedge clk);

        pixel_valid = 0;
        pixel_in = 0;

        $display("Valid pixels checked : %0d", valid_count);
        $display("Detected edge pixels : %0d", edge_count);

        if (errors == 0)
            $display("TEST RESULT: PASS");
        else
            $display("TEST RESULT: FAIL");

    end
    endtask

    // ================================================
    // MAIN TEST SEQUENCE
    // ================================================

    initial begin

        errors = 0;
        valid_count = 0;
        edge_count = 0;

        clk = 0;
        rst = 0;
        frame_start = 0;
        pixel_valid = 0;
        pixel_in = 0;

        $display("");
        $display("**************************************");
        $display(" SOBEL CORE VERIFICATION STARTED");
        $display("**************************************");

        // Initial reset

        reset_dut();

        // TEST 1: Constant image

        run_test(
            0,
            "CONSTANT IMAGE"
        );

        // TEST 2: Vertical edge

        run_test(
            1,
            "VERTICAL EDGE"
        );

        // TEST 3: Horizontal edge

        run_test(
            2,
            "HORIZONTAL EDGE"
        );

        // Final report

        $display("");
        $display("**************************************");
        $display(" FINAL VERIFICATION REPORT");
        $display("**************************************");

        if (errors == 0)
            $display("OVERALL RESULT: PASS");
        else
            $display("OVERALL RESULT: FAIL");

        $display("Total errors: %0d", errors);

        $display("**************************************");

        #20;

        $finish;

    end

endmodule
