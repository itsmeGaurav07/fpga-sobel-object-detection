
`timescale 1ns / 1ps

module tb_sobel_axis_multiframe;

    parameter IMG_WIDTH  = 8;
    parameter IMG_HEIGHT = 8;
    parameter TOTAL_PIXELS = IMG_WIDTH * IMG_HEIGHT;
    parameter OUTPUTS_PER_FRAME = (IMG_WIDTH-2) * (IMG_HEIGHT-2);
    parameter TOTAL_OUTPUTS = 2 * OUTPUTS_PER_FRAME;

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

    reg [7:0] frame0 [0:TOTAL_PIXELS-1];
    reg [7:0] frame1 [0:TOTAL_PIXELS-1];
    reg [7:0] expected [0:TOTAL_OUTPUTS-1];

    integer input_count = 0;
    integer output_count = 0;
    integer tlast_count = 0;
    integer errors = 0;
    integer cycle_count = 0;

    integer x, y, f;
    integer p00, p01, p02;
    integer p10, p12;
    integer p20, p21, p22;
    integer gx, gy, magnitude;
    integer out_index;

    reg previous_stall = 0;
    reg [7:0] previous_data;
    reg previous_last;

    always #5 aclk = ~aclk;

    // DUT
    sobel_axis_wrapper #(
        .IMG_WIDTH(IMG_WIDTH),
        .IMG_HEIGHT(IMG_HEIGHT),
        .THRESHOLD(100),
        .FIFO_DEPTH(16)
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

    // Generate two different frames and calculate
    // independent reference Sobel outputs.
    initial begin

        for (y = 0; y < IMG_HEIGHT; y = y + 1) begin
            for (x = 0; x < IMG_WIDTH; x = x + 1) begin

                // Frame 0: Four intensity regions
                if (x < 4 && y < 4)
                    frame0[y*IMG_WIDTH+x] = 20;
                else if (x >= 4 && y < 4)
                    frame0[y*IMG_WIDTH+x] = 45;
                else if (x < 4 && y >= 4)
                    frame0[y*IMG_WIDTH+x] = 220;
                else
                    frame0[y*IMG_WIDTH+x] = 245;

                // Frame 1: Different spatial pattern
                frame1[y*IMG_WIDTH+x] =
                    (x*31 + y*17 + (((x+y)%2)*73)) % 256;

            end
        end

        // Independent reference calculation
        for (f = 0; f < 2; f = f + 1) begin

            for (y = 1; y < IMG_HEIGHT-1; y = y + 1) begin
                for (x = 1; x < IMG_WIDTH-1; x = x + 1) begin

                    if (f == 0) begin
                        p00 = frame0[(y-1)*IMG_WIDTH+(x-1)];
                        p01 = frame0[(y-1)*IMG_WIDTH+x];
                        p02 = frame0[(y-1)*IMG_WIDTH+(x+1)];

                        p10 = frame0[y*IMG_WIDTH+(x-1)];
                        p12 = frame0[y*IMG_WIDTH+(x+1)];

                        p20 = frame0[(y+1)*IMG_WIDTH+(x-1)];
                        p21 = frame0[(y+1)*IMG_WIDTH+x];
                        p22 = frame0[(y+1)*IMG_WIDTH+(x+1)];
                    end
                    else begin
                        p00 = frame1[(y-1)*IMG_WIDTH+(x-1)];
                        p01 = frame1[(y-1)*IMG_WIDTH+x];
                        p02 = frame1[(y-1)*IMG_WIDTH+(x+1)];

                        p10 = frame1[y*IMG_WIDTH+(x-1)];
                        p12 = frame1[y*IMG_WIDTH+(x+1)];

                        p20 = frame1[(y+1)*IMG_WIDTH+(x-1)];
                        p21 = frame1[(y+1)*IMG_WIDTH+x];
                        p22 = frame1[(y+1)*IMG_WIDTH+(x+1)];
                    end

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

                    out_index = f*OUTPUTS_PER_FRAME
                              + (y-1)*(IMG_WIDTH-2)
                              + (x-1);

                    // MATCHES RTL: gradient >= THRESHOLD
                    if (magnitude >= 100)
                        expected[out_index] = 8'hFF;
                    else
                        expected[out_index] = 8'h00;

                end
            end
        end

        $display("---------------------------------------");
        $display("MULTI-FRAME AXI TEST STARTING");
        $display("---------------------------------------");

        // Reset
        repeat (5) @(posedge aclk);
        @(negedge aclk);
        aresetn = 1;

        // Send two consecutive frames
        send_frame(0);
        send_frame(1);

        // Wait for all expected output pixels
        wait (output_count == TOTAL_OUTPUTS);

        @(posedge aclk);
        #1;

        $display("---------------------------------------");
        $display("Input handshakes : %0d", input_count);
        $display("Output handshakes: %0d", output_count);
        $display("Expected outputs : %0d", TOTAL_OUTPUTS);
        $display("TLAST count      : %0d", tlast_count);
        $display("Errors           : %0d", errors);
        $display("---------------------------------------");

        if (input_count == 2*TOTAL_PIXELS &&
            output_count == TOTAL_OUTPUTS &&
            tlast_count == 2 &&
            errors == 0) begin

            $display("RESULT: MULTI-FRAME AXI TEST PASSED");
        end
        else begin
            $display("RESULT: MULTI-FRAME AXI TEST FAILED");
        end

        $finish;
    end

    // Input driver
    // Holds each beat until the AXI handshake occurs.
    task send_frame;
        input integer frame_number;

        integer i;
        reg accepted;

        begin
            for (i = 0; i < TOTAL_PIXELS; i = i + 1) begin

                @(negedge aclk);

                if (frame_number == 0)
                    s_axis_tdata = frame0[i];
                else
                    s_axis_tdata = frame1[i];

                s_axis_tvalid = 1;
                s_axis_tlast = (i == TOTAL_PIXELS-1);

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

    // Output backpressure pattern
    always @(negedge aclk) begin

        if (!aresetn) begin
            m_axis_tready = 0;
            cycle_count = 0;
        end
        else begin
            cycle_count = cycle_count + 1;
            m_axis_tready = ((cycle_count % 13) < 7);
        end

    end

    // AXI input/output monitors
    always @(posedge aclk) begin

        if (aresetn) begin

            // Input handshake count
            if (s_axis_tvalid && s_axis_tready)
                input_count = input_count + 1;

            // Check output stability during backpressure
            if (previous_stall) begin

                if (!m_axis_tvalid ||
                    m_axis_tdata !== previous_data ||
                    m_axis_tlast !== previous_last) begin

                    $display("ERROR: Output changed during stall");
                    errors = errors + 1;

                end
            end

            previous_stall = m_axis_tvalid && !m_axis_tready;

            if (previous_stall) begin
                previous_data = m_axis_tdata;
                previous_last = m_axis_tlast;
            end

            // Output handshake and reference comparison
            if (m_axis_tvalid && m_axis_tready) begin

                if (output_count < TOTAL_OUTPUTS) begin

                    if (m_axis_tdata !== expected[output_count]) begin

                        $display(
                            "DATA ERROR: index=%0d expected=%h actual=%h",
                            output_count,
                            expected[output_count],
                            m_axis_tdata
                        );

                        errors = errors + 1;

                    end

                    // Expected TLAST at the end of each frame
                    if (output_count == OUTPUTS_PER_FRAME-1 ||
                        output_count == TOTAL_OUTPUTS-1) begin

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

            // FIFO overflow check
            if (dut.fifo_count > 16) begin

                $display("ERROR: FIFO overflow");
                errors = errors + 1;

            end

        end
    end

    // Watchdog
    initial begin

        #100000;

        $display("ERROR: WATCHDOG TIMEOUT");
        $display("Inputs=%0d Outputs=%0d", input_count, output_count);

        $finish;

    end

endmodule
