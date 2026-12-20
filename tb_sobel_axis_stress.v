
`timescale 1ns / 1ps

module tb_sobel_axis_stress;

    parameter IMG_WIDTH = 8;
    parameter IMG_HEIGHT = 8;
    parameter TOTAL_PIXELS = IMG_WIDTH * IMG_HEIGHT;

    parameter FRAMES = 4;
    parameter OUTPUTS_PER_FRAME = (IMG_WIDTH-2) * (IMG_HEIGHT-2);
    parameter TOTAL_OUTPUTS = FRAMES * OUTPUTS_PER_FRAME;

    parameter FIFO_DEPTH = 16;
    parameter THRESHOLD = 100;

    reg aclk = 0;
    reg aresetn = 0;

    reg [7:0] s_axis_tdata = 0;
    reg s_axis_tvalid = 0;
    wire s_axis_tready;
    reg s_axis_tlast = 0;

    wire [7:0] m_axis_tdata;
    wire m_axis_tvalid;
    reg m_axis_tready = 0;
    wire m_axis_tlast;

    // Four input frames stored in one array
    reg [7:0] image [0:FRAMES*TOTAL_PIXELS-1];

    // Expected Sobel outputs
    reg [7:0] expected [0:TOTAL_OUTPUTS-1];

    integer input_count = 0;
    integer output_count = 0;
    integer tlast_count = 0;
    integer errors = 0;

    integer cycle_count = 0;
    integer stall_cycles = 0;
    integer input_wait_cycles = 0;

    integer max_fifo_count = 0;

    integer x, y, f;
    integer p00, p01, p02;
    integer p10, p12;
    integer p20, p21, p22;

    integer gx, gy, magnitude;
    integer out_index;
    integer image_index;

    reg previous_stall = 0;
    reg [7:0] previous_data;
    reg previous_last;

    always #5 aclk = ~aclk;

    // =================================================
    // DUT
    // =================================================

    sobel_axis_wrapper #(
        .IMG_WIDTH(IMG_WIDTH),
        .IMG_HEIGHT(IMG_HEIGHT),
        .THRESHOLD(THRESHOLD),
        .FIFO_DEPTH(FIFO_DEPTH)
    ) dut (
        .aclk(aclk),
        .aresetn(aresetn),

        .s_axis_tdata(s_axis_tdata),
        .s_axis_tvalid(s_axis_tvalid),
        .s_axis_tready(s_axis_tready),
        .s_axis_tlast(s_axis_tlast),

        .m_axis_tdata(m_axis_tdata),
        .m_axis_tvalid(m_axis_tvalid),
        .m_axis_tready(m_axis_tready),
        .m_axis_tlast(m_axis_tlast)
    );

    // =================================================
    // GENERATE FOUR DIFFERENT FRAMES
    // =================================================

    initial begin

        for (f = 0; f < FRAMES; f = f + 1) begin

            for (y = 0; y < IMG_HEIGHT; y = y + 1) begin

                for (x = 0; x < IMG_WIDTH; x = x + 1) begin

                    image_index = f*TOTAL_PIXELS
                                + y*IMG_WIDTH + x;

                    case (f)

                        0: begin
                            if (x < 4 && y < 4)
                                image[image_index] = 20;
                            else if (x >= 4 && y < 4)
                                image[image_index] = 45;
                            else if (x < 4 && y >= 4)
                                image[image_index] = 220;
                            else
                                image[image_index] = 245;
                        end

                        1: begin
                            image[image_index] =
                                (x*31 + y*17 +
                                (((x+y)%2)*73)) % 256;
                        end

                        2: begin
                            image[image_index] =
                                (x*19 + y*43 + f*29) % 256;
                        end

                        3: begin
                            image[image_index] =
                                ((x*37) + (y*11) +
                                ((x*y*7)%101)) % 256;
                        end

                        default: begin
                            image[image_index] = 0;
                        end

                    endcase

                end
            end
        end

        // =================================================
        // INDEPENDENT SOBEL REFERENCE CALCULATION
        // =================================================

        for (f = 0; f < FRAMES; f = f + 1) begin

            for (y = 1; y < IMG_HEIGHT-1; y = y + 1) begin

                for (x = 1; x < IMG_WIDTH-1; x = x + 1) begin

                    p00 = image[f*TOTAL_PIXELS +
                                (y-1)*IMG_WIDTH + (x-1)];

                    p01 = image[f*TOTAL_PIXELS +
                                (y-1)*IMG_WIDTH + x];

                    p02 = image[f*TOTAL_PIXELS +
                                (y-1)*IMG_WIDTH + (x+1)];

                    p10 = image[f*TOTAL_PIXELS +
                                y*IMG_WIDTH + (x-1)];

                    p12 = image[f*TOTAL_PIXELS +
                                y*IMG_WIDTH + (x+1)];

                    p20 = image[f*TOTAL_PIXELS +
                                (y+1)*IMG_WIDTH + (x-1)];

                    p21 = image[f*TOTAL_PIXELS +
                                (y+1)*IMG_WIDTH + x];

                    p22 = image[f*TOTAL_PIXELS +
                                (y+1)*IMG_WIDTH + (x+1)];

                    gx = -p00 + p02
                         - 2*p10 + 2*p12
                         - p20 + p22;

                    gy = -p00 - 2*p01 - p02
                         + p20 + 2*p21 + p22;

                    if (gx < 0)
                        gx = -gx;

                    if (gy < 0)
                        gy = -gy;

                    magnitude = gx + gy;

                    out_index =
                        f*OUTPUTS_PER_FRAME
                        + (y-1)*(IMG_WIDTH-2)
                        + (x-1);

                    // Match the RTL threshold comparator
                    if (magnitude >= THRESHOLD)
                        expected[out_index] = 8'hFF;
                    else
                        expected[out_index] = 8'h00;

                end
            end
        end

        // =================================================
        // START TEST
        // =================================================

        $display("------------------------------------------");
        $display("AXI FIFO STRESS TEST STARTING");
        $display("------------------------------------------");

        repeat (5) @(posedge aclk);

        @(negedge aclk);
        aresetn = 1;

        // Send four consecutive frames
        for (f = 0; f < FRAMES; f = f + 1) begin
            send_frame(f);
        end

        // Wait for every expected output
        wait (output_count == TOTAL_OUTPUTS);

        // Allow final monitor updates
        @(posedge aclk);
        #1;

        $display("------------------------------------------");
        $display("AXI FIFO STRESS TEST RESULTS");
        $display("------------------------------------------");

        $display("Frames processed  : %0d", FRAMES);
        $display("Input handshakes  : %0d", input_count);
        $display("Expected inputs   : %0d", FRAMES*TOTAL_PIXELS);

        $display("Output handshakes : %0d", output_count);
        $display("Expected outputs  : %0d", TOTAL_OUTPUTS);

        $display("TLAST count       : %0d", tlast_count);

        $display("Output stall cycles: %0d", stall_cycles);
        $display("Input wait cycles  : %0d", input_wait_cycles);

        $display("Maximum FIFO count : %0d", max_fifo_count);

        $display("Errors             : %0d", errors);

        $display("------------------------------------------");

        if (input_count == FRAMES*TOTAL_PIXELS &&
            output_count == TOTAL_OUTPUTS &&
            tlast_count == FRAMES &&
            errors == 0 &&
            stall_cycles > 0 &&
            input_wait_cycles > 0) begin

            $display("RESULT: AXI FIFO STRESS TEST PASSED");

        end
        else begin

            $display("RESULT: AXI FIFO STRESS TEST FAILED");

        end

        $finish;

    end

    // =================================================
    // INPUT DRIVER
    // =================================================

    task send_frame;

        input integer frame_number;

        integer i;
        reg accepted;

        begin

            for (i = 0; i < TOTAL_PIXELS; i = i + 1) begin

                @(negedge aclk);

                s_axis_tdata =
                    image[frame_number*TOTAL_PIXELS+i];

                s_axis_tvalid = 1;

                s_axis_tlast =
                    (i == TOTAL_PIXELS-1);

                accepted = 0;

                while (accepted == 0) begin

                    @(posedge aclk);

                    if (s_axis_tready)
                        accepted = 1;

                end

            end

            @(negedge aclk);

            s_axis_tvalid = 0;
            s_axis_tlast = 0;

        end

    endtask

    // =================================================
    // OUTPUT BACKPRESSURE GENERATOR
    // =================================================

    // First, block the output for 100 cycles.
    // Then allow short bursts of output transfers.

    always @(negedge aclk) begin

        if (!aresetn) begin

            m_axis_tready = 0;
            cycle_count = 0;

        end

        else begin

            cycle_count = cycle_count + 1;

            if (cycle_count <= 100) begin

                m_axis_tready = 0;

            end

            else begin

                // 3 ready cycles followed by 17 stalled cycles
                m_axis_tready = ((cycle_count % 20) < 3);

            end

        end

    end

    // =================================================
    // AXI MONITOR
    // =================================================

    always @(posedge aclk) begin

        if (aresetn) begin

            // -----------------------------------------
            // INPUT HANDSHAKE
            // -----------------------------------------

            if (s_axis_tvalid && s_axis_tready)
                input_count = input_count + 1;

            if (s_axis_tvalid && !s_axis_tready)
                input_wait_cycles = input_wait_cycles + 1;

            // -----------------------------------------
            // OUTPUT STALL MONITOR
            // -----------------------------------------

            if (m_axis_tvalid && !m_axis_tready)
                stall_cycles = stall_cycles + 1;

            // Check that stalled output remains stable
            if (previous_stall) begin

                if (!m_axis_tvalid ||
                    m_axis_tdata !== previous_data ||
                    m_axis_tlast !== previous_last) begin

                    $display(
                        "ERROR: Output changed during backpressure"
                    );

                    errors = errors + 1;

                end

            end

            previous_stall =
                m_axis_tvalid && !m_axis_tready;

            if (previous_stall) begin

                previous_data = m_axis_tdata;
                previous_last = m_axis_tlast;

            end

            // -----------------------------------------
            // OUTPUT HANDSHAKE
            // -----------------------------------------

            if (m_axis_tvalid && m_axis_tready) begin

                if (output_count < TOTAL_OUTPUTS) begin

                    // Compare actual and expected pixels
                    if (m_axis_tdata !== expected[output_count]) begin

                        $display(
                            "DATA ERROR: index=%0d expected=%h actual=%h",
                            output_count,
                            expected[output_count],
                            m_axis_tdata
                        );

                        errors = errors + 1;

                    end

                    // Check TLAST at the end of every frame
                    if ((output_count % OUTPUTS_PER_FRAME) ==
                        OUTPUTS_PER_FRAME-1) begin

                        if (m_axis_tlast !== 1'b1) begin

                            $display(
                                "ERROR: Missing TLAST at output %0d",
                                output_count
                            );

                            errors = errors + 1;

                        end

                    end

                    else begin

                        if (m_axis_tlast !== 1'b0) begin

                            $display(
                                "ERROR: Unexpected TLAST at output %0d",
                                output_count
                            );

                            errors = errors + 1;

                        end

                    end

                end

                else begin

                    $display("ERROR: Unexpected extra output");

                    errors = errors + 1;

                end

                if (m_axis_tlast)
                    tlast_count = tlast_count + 1;

                output_count = output_count + 1;

            end

            // -----------------------------------------
            // FIFO OCCUPANCY MONITOR
            // -----------------------------------------

            if (dut.fifo_count > max_fifo_count)
                max_fifo_count = dut.fifo_count;

            if (dut.fifo_count > FIFO_DEPTH) begin

                $display(
                    "ERROR: FIFO overflow, count=%0d",
                    dut.fifo_count
                );

                errors = errors + 1;

            end

        end

    end

    // =================================================
    // WATCHDOG
    // =================================================

    initial begin

        #200000;

        $display("------------------------------------------");
        $display("ERROR: STRESS TEST WATCHDOG TIMEOUT");
        $display("Inputs  : %0d", input_count);
        $display("Outputs : %0d", output_count);
        $display("TLAST   : %0d", tlast_count);
        $display("------------------------------------------");

        $finish;

    end

endmodule
