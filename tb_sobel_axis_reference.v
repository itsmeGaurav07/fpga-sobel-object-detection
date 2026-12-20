
`timescale 1ns / 1ps

module tb_sobel_axis_reference;

    // ------------------------------------------------
    // CONFIGURATION
    // ------------------------------------------------

    localparam IMG_WIDTH   = 8;
    localparam IMG_HEIGHT  = 8;
    localparam THRESHOLD   = 100;
    localparam FIFO_DEPTH  = 16;

    localparam TOTAL_INPUTS  = IMG_WIDTH * IMG_HEIGHT;
    localparam TOTAL_OUTPUTS = (IMG_WIDTH-2)*(IMG_HEIGHT-2);

    // ------------------------------------------------
    // CLOCK AND RESET
    // ------------------------------------------------

    reg aclk;
    reg aresetn;

    initial aclk = 0;
    always #5 aclk = ~aclk;

    // ------------------------------------------------
    // AXI INPUT
    // ------------------------------------------------

    reg [7:0] s_axis_tdata;
    reg       s_axis_tvalid;
    wire      s_axis_tready;
    reg       s_axis_tlast;

    // ------------------------------------------------
    // AXI OUTPUT
    // ------------------------------------------------

    wire [7:0] m_axis_tdata;
    wire       m_axis_tvalid;
    reg        m_axis_tready;
    wire       m_axis_tlast;

    // ------------------------------------------------
    // TEST DATA
    // ------------------------------------------------

    reg [7:0] image [0:TOTAL_INPUTS-1];
    reg [7:0] expected [0:TOTAL_OUTPUTS-1];

    integer input_count;
    integer output_count;
    integer errors;
    integer tlast_count;
    integer stall_count;

    integer i;
    integer j;

    // ------------------------------------------------
    // DUT
    // ------------------------------------------------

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

    // ------------------------------------------------
    // INDEPENDENT REFERENCE MODEL
    // ------------------------------------------------

    task calculate_reference;

        integer x, y, k;
        integer p00, p01, p02;
        integer p10, p12;
        integer p20, p21, p22;
        integer gx, gy, magnitude;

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

            $display("Reference model generated: %0d pixels", k);
        end
    endtask

    // ------------------------------------------------
    // OUTPUT BACKPRESSURE GENERATOR
    // Six ready cycles followed by four stalled cycles.
    // ------------------------------------------------

    integer ready_phase;

    always @(negedge aclk) begin
        if (!aresetn) begin
            m_axis_tready <= 1'b0;
            ready_phase <= 0;
        end
        else begin
            ready_phase <= ready_phase + 1;

            if ((ready_phase % 10) < 6)
                m_axis_tready <= 1'b1;
            else
                m_axis_tready <= 1'b0;
        end
    end

    // ------------------------------------------------
    // AXI INPUT DRIVER
    // Holds VALID and DATA until handshake.
    // ------------------------------------------------

    task send_beat;

        input [7:0] data;
        input last;

        reg accepted;

        begin
            accepted = 0;

            @(negedge aclk);

            s_axis_tdata  = data;
            s_axis_tlast  = last;
            s_axis_tvalid = 1'b1;

            while (accepted == 0) begin
                @(posedge aclk);

                if (s_axis_tready === 1'b1)
                    accepted = 1;
            end

            @(negedge aclk);

            s_axis_tvalid = 1'b0;
            s_axis_tlast  = 1'b0;
            s_axis_tdata  = 0;
        end
    endtask

    // ------------------------------------------------
    // AXI MONITOR
    // ------------------------------------------------

    reg previous_stall;
    reg [7:0] previous_data;
    reg previous_last;

    always @(posedge aclk) begin

        if (!aresetn) begin
            input_count = 0;
            output_count = 0;
            errors = 0;
            tlast_count = 0;
            stall_count = 0;

            previous_stall = 0;
            previous_data = 0;
            previous_last = 0;
        end
        else begin

            // Check output stability during backpressure.
            if (previous_stall) begin

                if (m_axis_tvalid !== 1'b1 ||
                    m_axis_tdata !== previous_data ||
                    m_axis_tlast !== previous_last) begin

                    $display("ERROR: AXI output changed during stall.");
                    errors = errors + 1;
                end
            end

            // Record current stall state.
            previous_stall =
                (m_axis_tvalid === 1'b1) &&
                (m_axis_tready === 1'b0);

            if (previous_stall) begin
                previous_data = m_axis_tdata;
                previous_last = m_axis_tlast;
                stall_count = stall_count + 1;
            end

            // Count accepted input pixels.
            if (s_axis_tvalid && s_axis_tready)
                input_count = input_count + 1;

            // Check accepted output pixels.
            if (m_axis_tvalid && m_axis_tready) begin

                if (output_count < TOTAL_OUTPUTS) begin

                    if (m_axis_tdata !== expected[output_count]) begin

                        $display(
                            "DATA ERROR index=%0d expected=%h actual=%h",
                            output_count,
                            expected[output_count],
                            m_axis_tdata
                        );

                        errors = errors + 1;
                    end

                    // TLAST must occur only on final output.
                    if (m_axis_tlast !==
                        (output_count == TOTAL_OUTPUTS-1)) begin

                        $display(
                            "TLAST ERROR at output index=%0d value=%b",
                            output_count,
                            m_axis_tlast
                        );

                        errors = errors + 1;
                    end

                end
                else begin

                    $display("ERROR: Unexpected extra output.");
                    errors = errors + 1;

                end

                if (m_axis_tlast)
                    tlast_count = tlast_count + 1;

                $display(
                    "AXI OUTPUT index=%0d data=%h last=%b",
                    output_count,
                    m_axis_tdata,
                    m_axis_tlast
                );

                output_count = output_count + 1;

            end

            // Internal FIFO safety monitor.
            if (dut.fifo_count > FIFO_DEPTH) begin
                $display("ERROR: FIFO count exceeded depth.");
                errors = errors + 1;
            end

        end
    end

    // ------------------------------------------------
    // MAIN TEST
    // ------------------------------------------------

    initial begin

        $display("");
        $display("======================================");
        $display("      SOBEL AXI WRAPPER TEST");
        $display("======================================");

        aresetn = 0;

        s_axis_tdata = 0;
        s_axis_tvalid = 0;
        s_axis_tlast = 0;

        m_axis_tready = 0;

        input_count = 0;
        output_count = 0;
        errors = 0;
        tlast_count = 0;
        stall_count = 0;

        // Generate test image.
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

        calculate_reference();

        // Reset
        repeat (5) @(negedge aclk);
        aresetn = 1;

        $display("Reset released. Sending frame.");

        // Send all pixels.
        for (i = 0; i < TOTAL_INPUTS; i = i + 1) begin

            if (i == TOTAL_INPUTS-1)
                send_beat(image[i], 1'b1);
            else
                send_beat(image[i], 1'b0);

        end

        $display("All input pixels transmitted.");

        // Wait until all expected outputs are accepted.
        wait(output_count == TOTAL_OUTPUTS);

        repeat (5) @(negedge aclk);

        #1;

        // Final report.
        $display("");
        $display("======================================");
        $display("          AXI TEST RESULTS");
        $display("======================================");

        $display("Input handshakes : %0d", input_count);
        $display("Output handshakes: %0d", output_count);
        $display("Expected outputs : %0d", TOTAL_OUTPUTS);
        $display("TLAST count      : %0d", tlast_count);
        $display("Stall cycles     : %0d", stall_count);
        $display("Errors           : %0d", errors);

        if (input_count != TOTAL_INPUTS)
            errors = errors + 1;

        if (output_count != TOTAL_OUTPUTS)
            errors = errors + 1;

        if (tlast_count != 1)
            errors = errors + 1;

        if (stall_count == 0) begin
            $display("WARNING: No output stalls were exercised.");
            errors = errors + 1;
        end

        if (errors == 0)
            $display("RESULT: AXI TEST PASSED");
        else
            $display("RESULT: AXI TEST FAILED");

        $display("======================================");

        $finish;
    end

    // ------------------------------------------------
    // WATCHDOG
    // ------------------------------------------------

    initial begin
        #100000;

        $display("");
        $display("ERROR: AXI TEST WATCHDOG TIMEOUT");
        $display("Input handshakes : %0d", input_count);
        $display("Output handshakes: %0d", output_count);
        $display("TLAST count      : %0d", tlast_count);

        $finish;
    end

endmodule

`timescale 1ns / 1ps

module tb_sobel_axis_reference;

    // ------------------------------------------------
    // CONFIGURATION
    // ------------------------------------------------

    localparam IMG_WIDTH   = 8;
    localparam IMG_HEIGHT  = 8;
    localparam THRESHOLD   = 100;
    localparam FIFO_DEPTH  = 16;

    localparam TOTAL_INPUTS  = IMG_WIDTH * IMG_HEIGHT;
    localparam TOTAL_OUTPUTS = (IMG_WIDTH-2)*(IMG_HEIGHT-2);

    // ------------------------------------------------
    // CLOCK AND RESET
    // ------------------------------------------------

    reg aclk;
    reg aresetn;

    initial aclk = 0;
    always #5 aclk = ~aclk;

    // ------------------------------------------------
    // AXI INPUT
    // ------------------------------------------------

    reg [7:0] s_axis_tdata;
    reg       s_axis_tvalid;
    wire      s_axis_tready;
    reg       s_axis_tlast;

    // ------------------------------------------------
    // AXI OUTPUT
    // ------------------------------------------------

    wire [7:0] m_axis_tdata;
    wire       m_axis_tvalid;
    reg        m_axis_tready;
    wire       m_axis_tlast;

    // ------------------------------------------------
    // TEST DATA
    // ------------------------------------------------

    reg [7:0] image [0:TOTAL_INPUTS-1];
    reg [7:0] expected [0:TOTAL_OUTPUTS-1];

    integer input_count;
    integer output_count;
    integer errors;
    integer tlast_count;
    integer stall_count;

    integer i;
    integer j;

    // ------------------------------------------------
    // DUT
    // ------------------------------------------------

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

    // ------------------------------------------------
    // INDEPENDENT REFERENCE MODEL
    // ------------------------------------------------

    task calculate_reference;

        integer x, y, k;
        integer p00, p01, p02;
        integer p10, p12;
        integer p20, p21, p22;
        integer gx, gy, magnitude;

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

            $display("Reference model generated: %0d pixels", k);
        end
    endtask

    // ------------------------------------------------
    // OUTPUT BACKPRESSURE GENERATOR
    // Six ready cycles followed by four stalled cycles.
    // ------------------------------------------------

    integer ready_phase;

    always @(negedge aclk) begin
        if (!aresetn) begin
            m_axis_tready <= 1'b0;
            ready_phase <= 0;
        end
        else begin
            ready_phase <= ready_phase + 1;

            if ((ready_phase % 10) < 6)
                m_axis_tready <= 1'b1;
            else
                m_axis_tready <= 1'b0;
        end
    end

    // ------------------------------------------------
    // AXI INPUT DRIVER
    // Holds VALID and DATA until handshake.
    // ------------------------------------------------

    task send_beat;

        input [7:0] data;
        input last;

        reg accepted;

        begin
            accepted = 0;

            @(negedge aclk);

            s_axis_tdata  = data;
            s_axis_tlast  = last;
            s_axis_tvalid = 1'b1;

            while (accepted == 0) begin
                @(posedge aclk);

                if (s_axis_tready === 1'b1)
                    accepted = 1;
            end

            @(negedge aclk);

            s_axis_tvalid = 1'b0;
            s_axis_tlast  = 1'b0;
            s_axis_tdata  = 0;
        end
    endtask

    // ------------------------------------------------
    // AXI MONITOR
    // ------------------------------------------------

    reg previous_stall;
    reg [7:0] previous_data;
    reg previous_last;

    always @(posedge aclk) begin

        if (!aresetn) begin
            input_count = 0;
            output_count = 0;
            errors = 0;
            tlast_count = 0;
            stall_count = 0;

            previous_stall = 0;
            previous_data = 0;
            previous_last = 0;
        end
        else begin

            // Check output stability during backpressure.
            if (previous_stall) begin

                if (m_axis_tvalid !== 1'b1 ||
                    m_axis_tdata !== previous_data ||
                    m_axis_tlast !== previous_last) begin

                    $display("ERROR: AXI output changed during stall.");
                    errors = errors + 1;
                end
            end

            // Record current stall state.
            previous_stall =
                (m_axis_tvalid === 1'b1) &&
                (m_axis_tready === 1'b0);

            if (previous_stall) begin
                previous_data = m_axis_tdata;
                previous_last = m_axis_tlast;
                stall_count = stall_count + 1;
            end

            // Count accepted input pixels.
            if (s_axis_tvalid && s_axis_tready)
                input_count = input_count + 1;

            // Check accepted output pixels.
            if (m_axis_tvalid && m_axis_tready) begin

                if (output_count < TOTAL_OUTPUTS) begin

                    if (m_axis_tdata !== expected[output_count]) begin

                        $display(
                            "DATA ERROR index=%0d expected=%h actual=%h",
                            output_count,
                            expected[output_count],
                            m_axis_tdata
                        );

                        errors = errors + 1;
                    end

                    // TLAST must occur only on final output.
                    if (m_axis_tlast !==
                        (output_count == TOTAL_OUTPUTS-1)) begin

                        $display(
                            "TLAST ERROR at output index=%0d value=%b",
                            output_count,
                            m_axis_tlast
                        );

                        errors = errors + 1;
                    end

                end
                else begin

                    $display("ERROR: Unexpected extra output.");
                    errors = errors + 1;

                end

                if (m_axis_tlast)
                    tlast_count = tlast_count + 1;

                $display(
                    "AXI OUTPUT index=%0d data=%h last=%b",
                    output_count,
                    m_axis_tdata,
                    m_axis_tlast
                );

                output_count = output_count + 1;

            end

            // Internal FIFO safety monitor.
            if (dut.fifo_count > FIFO_DEPTH) begin
                $display("ERROR: FIFO count exceeded depth.");
                errors = errors + 1;
            end

        end
    end

    // ------------------------------------------------
    // MAIN TEST
    // ------------------------------------------------

    initial begin

        $display("");
        $display("======================================");
        $display("      SOBEL AXI WRAPPER TEST");
        $display("======================================");

        aresetn = 0;

        s_axis_tdata = 0;
        s_axis_tvalid = 0;
        s_axis_tlast = 0;

        m_axis_tready = 0;

        input_count = 0;
        output_count = 0;
        errors = 0;
        tlast_count = 0;
        stall_count = 0;

        // Generate test image.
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

        calculate_reference();

        // Reset
        repeat (5) @(negedge aclk);
        aresetn = 1;

        $display("Reset released. Sending frame.");

        // Send all pixels.
        for (i = 0; i < TOTAL_INPUTS; i = i + 1) begin

            if (i == TOTAL_INPUTS-1)
                send_beat(image[i], 1'b1);
            else
                send_beat(image[i], 1'b0);

        end

        $display("All input pixels transmitted.");

        // Wait until all expected outputs are accepted.
        wait(output_count == TOTAL_OUTPUTS);

        repeat (5) @(negedge aclk);

        #1;

        // Final report.
        $display("");
        $display("======================================");
        $display("          AXI TEST RESULTS");
        $display("======================================");

        $display("Input handshakes : %0d", input_count);
        $display("Output handshakes: %0d", output_count);
        $display("Expected outputs : %0d", TOTAL_OUTPUTS);
        $display("TLAST count      : %0d", tlast_count);
        $display("Stall cycles     : %0d", stall_count);
        $display("Errors           : %0d", errors);

        if (input_count != TOTAL_INPUTS)
            errors = errors + 1;

        if (output_count != TOTAL_OUTPUTS)
            errors = errors + 1;

        if (tlast_count != 1)
            errors = errors + 1;

        if (stall_count == 0) begin
            $display("WARNING: No output stalls were exercised.");
            errors = errors + 1;
        end

        if (errors == 0)
            $display("RESULT: AXI TEST PASSED");
        else
            $display("RESULT: AXI TEST FAILED");

        $display("======================================");

        $finish;
    end

    // ------------------------------------------------
    // WATCHDOG
    // ------------------------------------------------

    initial begin
        #100000;

        $display("");
        $display("ERROR: AXI TEST WATCHDOG TIMEOUT");
        $display("Input handshakes : %0d", input_count);
        $display("Output handshakes: %0d", output_count);
        $display("TLAST count      : %0d", tlast_count);

        $finish;
    end

endmodule
