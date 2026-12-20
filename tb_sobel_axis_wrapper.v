
`timescale 1ns / 1ps

module tb_sobel_axis_wrapper;

    // ================================================
    // TEST PARAMETERS
    // ================================================

    parameter IMG_WIDTH  = 8;
    parameter IMG_HEIGHT = 8;

    localparam EXPECTED_OUTPUTS =
        (IMG_WIDTH-2) * (IMG_HEIGHT-2);

    // ================================================
    // SIGNAL DECLARATIONS
    // ================================================

    reg aclk;
    reg aresetn;

    reg [7:0] s_axis_tdata;
    reg s_axis_tvalid;
    wire s_axis_tready;
    reg s_axis_tlast;
    reg s_axis_tuser;

    wire [7:0] m_axis_tdata;
    wire m_axis_tvalid;
    reg m_axis_tready;
    wire m_axis_tlast;
    wire m_axis_tuser;

    integer input_count;
    integer output_count;
    integer user_count;
    integer last_count;
    integer timeout_count;
    integer i;

    // ================================================
    // DUT
    // ================================================

    sobel_axis_wrapper #(
        .IMG_WIDTH  (IMG_WIDTH),
        .IMG_HEIGHT (IMG_HEIGHT),
        .THRESHOLD  (100),
        .FIFO_DEPTH (16)
    ) dut (
        .aclk          (aclk),
        .aresetn       (aresetn),

        .s_axis_tdata  (s_axis_tdata),
        .s_axis_tvalid (s_axis_tvalid),
        .s_axis_tready (s_axis_tready),
        .s_axis_tlast  (s_axis_tlast),
        .s_axis_tuser  (s_axis_tuser),

        .m_axis_tdata  (m_axis_tdata),
        .m_axis_tvalid (m_axis_tvalid),
        .m_axis_tready (m_axis_tready),
        .m_axis_tlast  (m_axis_tlast),
        .m_axis_tuser  (m_axis_tuser)
    );

    // ================================================
    // CLOCK GENERATION: 100 MHz
    // ================================================

    initial begin
        aclk = 1'b0;
        forever #5 aclk = ~aclk;
    end

    // ================================================
    // OUTPUT MONITOR
    // ================================================

    always @(posedge aclk) begin

        if (!aresetn) begin
            output_count <= 0;
            user_count   <= 0;
            last_count   <= 0;
        end
        else if (m_axis_tvalid && m_axis_tready) begin

            output_count <= output_count + 1;

            if (m_axis_tuser)
                user_count <= user_count + 1;

            if (m_axis_tlast)
                last_count <= last_count + 1;

            $display(
                "OUTPUT: TIME=%0t DATA=%02h USER=%b LAST=%b",
                $time,
                m_axis_tdata,
                m_axis_tuser,
                m_axis_tlast
            );

        end
    end

    // ================================================
    // TASK: SEND ONE PIXEL
    // ================================================

    task send_pixel;

        input [7:0] pixel;
        input first_pixel;
        input last_pixel_of_line;

        begin

            @(negedge aclk);

            s_axis_tdata  = pixel;
            s_axis_tvalid = 1'b1;
            s_axis_tuser  = first_pixel;
            s_axis_tlast  = last_pixel_of_line;

            // Wait until the AXI transfer completes.

            begin : WAIT_HANDSHAKE

                forever begin

                    @(posedge aclk);

                    if (s_axis_tready) begin
                        input_count = input_count + 1;
                        disable WAIT_HANDSHAKE;
                    end

                end

            end

            @(negedge aclk);

            s_axis_tvalid = 1'b0;
            s_axis_tuser  = 1'b0;
            s_axis_tlast  = 1'b0;

        end

    endtask

    // ================================================
    // MAIN TEST
    // ================================================

    initial begin

        // INITIALIZE

        aresetn = 1'b0;

        s_axis_tdata  = 8'd0;
        s_axis_tvalid = 1'b0;
        s_axis_tlast  = 1'b0;
        s_axis_tuser  = 1'b0;

        m_axis_tready = 1'b1;

        input_count   = 0;
        output_count  = 0;
        user_count    = 0;
        last_count    = 0;
        timeout_count = 0;

        $display("");
        $display("======================================");
        $display(" SOBEL AXI WRAPPER TEST START");
        $display("======================================");

        // RESET

        repeat (5) @(posedge aclk);

        @(negedge aclk);
        aresetn = 1'b1;

        repeat (2) @(posedge aclk);

        // ============================================
        // SEND 8x8 IMAGE
        //
        // First four rows: 20
        // Last four rows : 220
        // ============================================

        $display("Sending image: %0d x %0d",
                 IMG_WIDTH, IMG_HEIGHT);

        for (i = 0; i < IMG_WIDTH*IMG_HEIGHT; i = i+1) begin

            send_pixel(

                (i < IMG_WIDTH*(IMG_HEIGHT/2))
                    ? 8'd20 : 8'd220,

                (i == 0),

                ((i % IMG_WIDTH) == IMG_WIDTH-1)

            );

        end

        $display("Input transmission complete.");

        // ============================================
        // WAIT FOR OUTPUT PIXELS
        // ============================================

        timeout_count = 0;

        while (
            (output_count < EXPECTED_OUTPUTS) &&
            (timeout_count < 1000)
        ) begin

            @(posedge aclk);
            timeout_count = timeout_count + 1;

        end

        repeat (5) @(posedge aclk);

        // ============================================
        // DISPLAY RESULTS
        // ============================================

        $display("");
        $display("======================================");
        $display(" SOBEL AXI WRAPPER RESULTS");
        $display("======================================");

        $display("Input pixels expected : %0d",
                 IMG_WIDTH*IMG_HEIGHT);

        $display("Input pixels received : %0d",
                 input_count);

        $display("Output pixels expected: %0d",
                 EXPECTED_OUTPUTS);

        $display("Output pixels received: %0d",
                 output_count);

        $display("TUSER expected        : 1");
        $display("TUSER received        : %0d",
                 user_count);

        $display("TLAST expected        : %0d",
                 IMG_HEIGHT-2);

        $display("TLAST received        : %0d",
                 last_count);

        $display("======================================");

        // ============================================
        // PASS / FAIL
        // ============================================

        if (
            (input_count == IMG_WIDTH*IMG_HEIGHT) &&
            (output_count == EXPECTED_OUTPUTS) &&
            (user_count == 1) &&
            (last_count == IMG_HEIGHT-2)
        ) begin

            $display("RESULT: TEST PASSED");

        end
        else begin

            $display("RESULT: TEST FAILED");

        end

        $display("======================================");

        $finish;

    end

    // ================================================
    // GLOBAL SIMULATION TIMEOUT
    // ================================================

    initial begin

        #200000;

        $display("ERROR: GLOBAL SIMULATION TIMEOUT");

        $finish;

    end

endmodule
