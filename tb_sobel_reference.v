
`timescale 1ns / 1ps

module tb_sobel_reference;

    // ------------------------------------------------
    // CONFIGURATION
    // ------------------------------------------------

    parameter IMG_WIDTH  = 8;
    parameter IMG_HEIGHT = 8;
    parameter THRESHOLD  = 100;

    localparam TOTAL_INPUTS = IMG_WIDTH * IMG_HEIGHT;
    localparam TOTAL_OUTPUTS = (IMG_WIDTH-2)*(IMG_HEIGHT-2);

    // ------------------------------------------------
    // DUT SIGNALS
    // ------------------------------------------------

    reg clk;
    reg rst;
    reg frame_start;
    reg [7:0] pixel_in;
    reg pixel_valid;

    wire [7:0] edge_out;
    wire edge_valid;

    // ------------------------------------------------
    // TEST DATA
    // ------------------------------------------------

    reg [7:0] image [0:TOTAL_INPUTS-1];
    reg [7:0] expected [0:TOTAL_OUTPUTS-1];

    integer input_count;
    integer output_count;
    integer errors;

    integer i;
    integer j;

    // ------------------------------------------------
    // CLOCK GENERATION
    // ------------------------------------------------

    initial clk = 0;
    always #5 clk = ~clk;

    // ------------------------------------------------
    // DUT INSTANTIATION
    // ------------------------------------------------

    sobel_core_bram #(
        .IMG_WIDTH(IMG_WIDTH),
        .IMG_HEIGHT(IMG_HEIGHT),
        .THRESHOLD(THRESHOLD)
    ) dut (
        .clk(clk),
        .rst(rst),
        .frame_start(frame_start),
        .pixel_in(pixel_in),
        .pixel_valid(pixel_valid),
        .edge_out(edge_out),
        .edge_valid(edge_valid)
    );

    // ------------------------------------------------
    // INDEPENDENT SOBEL REFERENCE MODEL
    // ------------------------------------------------

    task calculate_reference;

        integer x;
        integer y;
        integer k;

        integer p00, p01, p02;
        integer p10, p12;
        integer p20, p21, p22;

        integer gx;
        integer gy;
        integer magnitude;

        begin

            k = 0;

            for (y = 2; y < IMG_HEIGHT; y = y + 1) begin

                for (x = 2; x < IMG_WIDTH; x = x + 1) begin

                    p00 = image[(y-2)*IMG_WIDTH + (x-2)];
                    p01 = image[(y-2)*IMG_WIDTH + (x-1)];
                    p02 = image[(y-2)*IMG_WIDTH + x];

                    p10 = image[(y-1)*IMG_WIDTH + (x-2)];
                    p12 = image[(y-1)*IMG_WIDTH + x];

                    p20 = image[y*IMG_WIDTH + (x-2)];
                    p21 = image[y*IMG_WIDTH + (x-1)];
                    p22 = image[y*IMG_WIDTH + x];

                    gx = p02 + 2*p12 + p22
                       - p00 - 2*p10 - p20;

                    gy = p20 + 2*p21 + p22
                       - p00 - 2*p01 - p02;

                    magnitude =
                        ((gx < 0) ? -gx : gx) +
                        ((gy < 0) ? -gy : gy);

                    if (magnitude >= THRESHOLD)
                        expected[k] = 8'hFF;
                    else
                        expected[k] = 8'h00;

                    k = k + 1;

                end
            end

            $display("DEBUG: Reference calculation completed.");
            $display("DEBUG: Expected output pixels = %0d", k);

        end

    endtask

    // ------------------------------------------------
    // SEND ONE PIXEL
    // ------------------------------------------------

    task send_pixel;

        input [7:0] data;
        input first_pixel;

        begin

            @(negedge clk);

            pixel_in = data;
            pixel_valid = 1'b1;
            frame_start = first_pixel;

            input_count = input_count + 1;

        end

    endtask

    // ------------------------------------------------
    // MAIN TEST
    // ------------------------------------------------

    initial begin

        $display("");
        $display("======================================");
        $display("       SOBEL REFERENCE TEST");
        $display("======================================");

        // Initial values

        rst = 1'b1;
        frame_start = 1'b0;
        pixel_in = 8'd0;
        pixel_valid = 1'b0;

        input_count = 0;
        output_count = 0;
        errors = 0;

        $display("DEBUG: Initializing image.");

        // Create a deterministic image containing
        // horizontal and vertical intensity changes.

        for (i = 0; i < IMG_HEIGHT; i = i + 1) begin

            for (j = 0; j < IMG_WIDTH; j = j + 1) begin

                if (j < IMG_WIDTH/2) begin

                    if (i < IMG_HEIGHT/2)
                        image[i*IMG_WIDTH+j] = 8'd20;
                    else
                        image[i*IMG_WIDTH+j] = 8'd45;

                end
                else begin

                    if (i < IMG_HEIGHT/2)
                        image[i*IMG_WIDTH+j] = 8'd220;
                    else
                        image[i*IMG_WIDTH+j] = 8'd245;

                end

            end
        end

        $display("DEBUG: Image initialized.");

        // Calculate independent expected output.

        calculate_reference();

        $display("DEBUG: Releasing reset.");

        // Reset duration

        repeat (5) @(negedge clk);

        rst = 1'b0;

        // Send first pixel with frame_start.

        send_pixel(image[0], 1'b1);

        // Send remaining pixels.

        for (i = 1; i < TOTAL_INPUTS; i = i + 1) begin

            send_pixel(image[i], 1'b0);

        end

        // Stop input stream.

        @(negedge clk);

        pixel_valid = 1'b0;
        frame_start = 1'b0;
        pixel_in = 8'd0;

        $display("DEBUG: All %0d input pixels sent.", input_count);

        // Allow pipeline to drain.

        repeat (20) @(negedge clk);

        // Allow monitor to finish its last update.

        #1;

        // Final report.

        $display("");
        $display("======================================");
        $display("          TEST RESULTS");
        $display("======================================");

        $display("Input pixels   : %0d", input_count);
        $display("Expected pixels: %0d", TOTAL_OUTPUTS);
        $display("Actual pixels  : %0d", output_count);
        $display("Pixel errors   : %0d", errors);

        if (input_count != TOTAL_INPUTS) begin
            $display("FAIL: Input pixel count incorrect.");
            errors = errors + 1;
        end

        if (output_count != TOTAL_OUTPUTS) begin
            $display("FAIL: Output pixel count incorrect.");
            errors = errors + 1;
        end

        if (errors == 0)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");

        $display("======================================");

        $finish;

    end

    // ------------------------------------------------
    // OUTPUT MONITOR AND PIXEL COMPARISON
    // ------------------------------------------------

    always @(negedge clk) begin

        if (rst == 1'b0 && edge_valid === 1'b1) begin

            if (output_count < TOTAL_OUTPUTS) begin

                if (edge_out !== expected[output_count]) begin

                    $display(
                        "PIXEL MISMATCH: Index=%0d Expected=%h Actual=%h",
                        output_count,
                        expected[output_count],
                        edge_out
                    );

                    errors = errors + 1;

                end
                else begin

                    $display(
                        "PIXEL PASS: Index=%0d Value=%h",
                        output_count,
                        edge_out
                    );

                end

            end
            else begin

                $display("ERROR: Unexpected additional output.");

                errors = errors + 1;

            end

            output_count = output_count + 1;

        end

    end

    // ------------------------------------------------
    // WATCHDOG
    // ------------------------------------------------

    initial begin

        #50000;

        $display("");
        $display("ERROR: WATCHDOG TIMEOUT!");
        $display("Input count  = %0d", input_count);
        $display("Output count = %0d", output_count);

        $finish;

    end

endmodule
