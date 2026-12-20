
`timescale 1ns / 1ps

module tb_sobel_axis_integrity;

    // ---------------------------------------------
    // PARAMETERS
    // ---------------------------------------------

    localparam IMG_WIDTH  = 8;
    localparam IMG_HEIGHT = 8;
    localparam THRESHOLD  = 100;
    localparam FIFO_DEPTH = 16;

    localparam EXPECTED_OUTPUTS =
        (IMG_WIDTH - 2) * (IMG_HEIGHT - 2);

    // ---------------------------------------------
    // CLOCK AND RESET
    // ---------------------------------------------

    reg aclk;
    reg aresetn;

    initial begin
        aclk = 0;
        forever #5 aclk = ~aclk;
    end

    // ---------------------------------------------
    // AXI STREAM INPUT
    // ---------------------------------------------

    reg  [7:0] s_axis_tdata;
    reg        s_axis_tvalid;
    wire       s_axis_tready;
    reg        s_axis_tlast;

    // ---------------------------------------------
    // AXI STREAM OUTPUT
    // ---------------------------------------------

    wire [7:0] m_axis_tdata;
    wire       m_axis_tvalid;
    reg        m_axis_tready;
    wire       m_axis_tlast;

    // ---------------------------------------------
    // DUT
    // ---------------------------------------------

    sobel_axis_wrapper #(
        .IMG_WIDTH  (IMG_WIDTH),
        .IMG_HEIGHT (IMG_HEIGHT),
        .THRESHOLD  (THRESHOLD),
        .FIFO_DEPTH (FIFO_DEPTH)
    ) dut (
        .aclk          (aclk),
        .aresetn       (aresetn),

        .s_axis_tdata  (s_axis_tdata),
        .s_axis_tvalid (s_axis_tvalid),
        .s_axis_tready (s_axis_tready),
        .s_axis_tlast  (s_axis_tlast),

        .m_axis_tdata  (m_axis_tdata),
        .m_axis_tvalid (m_axis_tvalid),
        .m_axis_tready (m_axis_tready),
        .m_axis_tlast  (m_axis_tlast)
    );

    // ---------------------------------------------
    // TEST COUNTERS
    // ---------------------------------------------

    integer input_count;
    integer output_count;
    integer tlast_count;
    integer stall_count;
    integer frame_count;

    integer row;
    integer col;
    integer pixel_value;

    integer errors;

    // ---------------------------------------------
    // BACKPRESSURE MONITOR
    // ---------------------------------------------

    reg stalled_previous;
    reg [7:0] held_data;
    reg held_last;

    always @(posedge aclk) begin

        if (!aresetn) begin
            stalled_previous <= 0;
            held_data <= 0;
            held_last <= 0;
        end
        else begin

            // Output must remain stable while stalled.

            if (stalled_previous) begin

                if (!m_axis_tvalid) begin
                    $display("ERROR: TVALID dropped during stall");
                    errors = errors + 1;
                end

                if (m_axis_tdata !== held_data) begin
                    $display("ERROR: TDATA changed during stall");
                    errors = errors + 1;
                end

                if (m_axis_tlast !== held_last) begin
                    $display("ERROR: TLAST changed during stall");
                    errors = errors + 1;
                end
            end

            stalled_previous <=
                m_axis_tvalid && !m_axis_tready;

            if (m_axis_tvalid && !m_axis_tready) begin
                held_data <= m_axis_tdata;
                held_last <= m_axis_tlast;
                stall_count = stall_count + 1;
            end

            // Count accepted output pixels.

            if (m_axis_tvalid && m_axis_tready) begin

                output_count = output_count + 1;

                if (m_axis_tlast) begin

                    tlast_count = tlast_count + 1;

                    if ((output_count % EXPECTED_OUTPUTS) != 0) begin
                        $display(
                            "ERROR: TLAST at unexpected output count %0d",
                            output_count
                        );
                        errors = errors + 1;
                    end

                end
            end
        end
    end

    // ---------------------------------------------
    // DMA INPUT TASK
    // Sends one pixel with a proper AXI handshake.
    // ---------------------------------------------

    task send_pixel;
        input [7:0] pixel;
        input       last_pixel;

        begin

            @(negedge aclk);

            s_axis_tdata  = pixel;
            s_axis_tvalid = 1'b1;
            s_axis_tlast  = last_pixel;

            // Hold the data until accepted.

            begin : WAIT_ACCEPT
                forever begin
                    @(posedge aclk);

                    if (s_axis_tready === 1'b1)
                        disable WAIT_ACCEPT;
                end
            end

            input_count = input_count + 1;

            @(negedge aclk);

            s_axis_tvalid = 1'b0;
            s_axis_tlast  = 1'b0;
            s_axis_tdata  = 8'd0;

        end
    endtask

    // ---------------------------------------------
    // SEND ONE COMPLETE FRAME
    // ---------------------------------------------

    task send_frame;
        input integer frame_number;

        begin

            $display(
                "Sending frame %0d",
                frame_number
            );

            for (row = 0; row < IMG_HEIGHT; row = row + 1) begin

                for (col = 0; col < IMG_WIDTH; col = col + 1) begin

                    // Deterministic test image.
                    // Different pixel values in each frame.

                    if (frame_number == 0)
                        pixel_value = (row * 17 + col * 9) & 255;
                    else
                        pixel_value = (255 - row * 13 - col * 7) & 255;

                    if ((row == IMG_HEIGHT-1) &&
                        (col == IMG_WIDTH-1))
                        send_pixel(pixel_value[7:0], 1'b1);
                    else
                        send_pixel(pixel_value[7:0], 1'b0);

                end
            end

        end
    endtask

    // ---------------------------------------------
    // MAIN TEST
    // ---------------------------------------------

    initial begin

        aresetn = 0;

        s_axis_tdata  = 0;
        s_axis_tvalid = 0;
        s_axis_tlast  = 0;

        m_axis_tready = 0;

        input_count  = 0;
        output_count = 0;
        tlast_count  = 0;
        stall_count  = 0;
        frame_count  = 0;
        errors       = 0;

        stalled_previous = 0;
        held_data = 0;
        held_last = 0;

        // Reset sequence.

        repeat (5) @(posedge aclk);

        @(negedge aclk);
        aresetn = 1;

        repeat (3) @(posedge aclk);

        // Introduce periodic output backpressure.

        fork

            begin
                forever begin
                    @(negedge aclk);

                    // Exercise stalls without permanently
                    // blocking the output stream.

                    if (($time / 10) % 7 < 3)
                        m_axis_tready = 0;
                    else
                        m_axis_tready = 1;
                end
            end

            begin

                // Frame 1.
                send_frame(0);

                // Frame 2.
                send_frame(1);

                // Wait for all expected outputs.

                wait (output_count == 2 * EXPECTED_OUTPUTS);

                // Allow final handshake/monitor updates.
                repeat (5) @(posedge aclk);

                disable fork;

                m_axis_tready = 1;

                $display("");
                $display("================================");
                $display("       SOBEL AXIS TEST RESULT");
                $display("================================");

                $display("Input pixels  : %0d", input_count);
                $display("Output pixels : %0d", output_count);
                $display("TLAST count   : %0d", tlast_count);
                $display("Stall cycles  : %0d", stall_count);
                $display("Errors        : %0d", errors);

                $display("--------------------------------");

                if (input_count != 2 * IMG_WIDTH * IMG_HEIGHT) begin
                    $display("FAIL: Incorrect input count");
                    errors = errors + 1;
                end

                if (output_count != 2 * EXPECTED_OUTPUTS) begin
                    $display("FAIL: Incorrect output count");
                    errors = errors + 1;
                end

                if (tlast_count != 2) begin
                    $display("FAIL: Expected exactly 2 TLAST signals");
                    errors = errors + 1;
                end

                if (stall_count == 0) begin
                    $display("FAIL: Backpressure was not exercised");
                    errors = errors + 1;
                end

                if (errors == 0) begin
                    $display("");
                    $display("SOBEL AXIS TEST PASSED");
                end
                else begin
                    $display("");
                    $display("SOBEL AXIS TEST FAILED");
                end

                $display("================================");

                $finish;

            end

        join

    end

    // ---------------------------------------------
    // SIMULATION TIMEOUT
    // ---------------------------------------------

    initial begin
        #200000;

        $display("ERROR: Simulation timeout");
        $finish;
    end

endmodule
