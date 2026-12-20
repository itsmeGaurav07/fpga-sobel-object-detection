    
    `timescale 1ns / 1ps
    
    module sobel_axis_wrapper #(
        parameter IMG_WIDTH  = 640,
        parameter IMG_HEIGHT = 480,
        parameter THRESHOLD  = 100,
        parameter FIFO_DEPTH = 16
    )(
        input  wire       aclk,
        input  wire       aresetn,
    
        // AXI4-Stream Slave Input
        input  wire [7:0] s_axis_tdata,
        input  wire       s_axis_tvalid,
        output wire       s_axis_tready,
        input  wire       s_axis_tlast,
    
        // AXI4-Stream Master Output
        output wire [7:0] m_axis_tdata,
        output wire       m_axis_tvalid,
        input  wire       m_axis_tready,
        output wire       m_axis_tlast
    );
    
        localparam COL_WIDTH =
            (IMG_WIDTH <= 1) ? 1 : $clog2(IMG_WIDTH);
    
        localparam ROW_WIDTH =
            (IMG_HEIGHT <= 1) ? 1 : $clog2(IMG_HEIGHT);
    
        localparam PTR_WIDTH = $clog2(FIFO_DEPTH);
        localparam COUNT_WIDTH = $clog2(FIFO_DEPTH + 1);
    
        // Reserve four FIFO entries for pipeline results.
        localparam FIFO_LIMIT = FIFO_DEPTH - 4;
    
        // -------------------------------------------------
        // FRAME START DETECTION
        // -------------------------------------------------
    
        reg frame_start_pending;
    
        wire input_transfer =
            s_axis_tvalid && s_axis_tready;
    
        wire core_frame_start =
            input_transfer && frame_start_pending;
    
        always @(posedge aclk) begin
            if (!aresetn) begin
                frame_start_pending <= 1'b1;
            end
            else if (input_transfer) begin
                if (s_axis_tlast)
                    frame_start_pending <= 1'b1;
                else if (frame_start_pending)
                    frame_start_pending <= 1'b0;
            end
        end
    
        // -------------------------------------------------
        // INPUT COORDINATE TRACKING
        // -------------------------------------------------
    
        reg [COL_WIDTH-1:0] input_col;
        reg [ROW_WIDTH-1:0] input_row;
    
        reg [COL_WIDTH-1:0] current_col;
        reg [ROW_WIDTH-1:0] current_row;
    
        always @(posedge aclk) begin
            if (!aresetn) begin
                input_col <= 0;
                input_row <= 0;
            end
            else if (input_transfer) begin
    
                if (frame_start_pending) begin
                    input_col <= 1;
                    input_row <= 0;
                end
                else if (s_axis_tlast) begin
                    input_col <= 0;
                    input_row <= 0;
                end
                else if (input_col == IMG_WIDTH-1) begin
                    input_col <= 0;
    
                    if (input_row == IMG_HEIGHT-1)
                        input_row <= 0;
                    else
                        input_row <= input_row + 1'b1;
                end
                else begin
                    input_col <= input_col + 1'b1;
                end
            end
        end
    
        always @(*) begin
            current_col = frame_start_pending ? 0 : input_col;
            current_row = frame_start_pending ? 0 : input_row;
        end
    
        // -------------------------------------------------
        // SOBEL CORE
        // -------------------------------------------------
    
        wire [7:0] sobel_edge;
        wire       sobel_valid;
    
        sobel_core_bram #(
            .IMG_WIDTH (IMG_WIDTH),
            .IMG_HEIGHT(IMG_HEIGHT),
            .THRESHOLD (THRESHOLD)
        ) sobel_inst (
            .clk         (aclk),
            .rst         (~aresetn),
            .frame_start (core_frame_start),
            .pixel_in    (s_axis_tdata),
            .pixel_valid (input_transfer),
            .edge_out    (sobel_edge),
            .edge_valid  (sobel_valid)
        );
    
        // -------------------------------------------------
        // METADATA PIPELINE
        // Retains the original four-stage alignment.
        // -------------------------------------------------
    
        reg [COL_WIDTH-1:0] col_pipe0, col_pipe1;
        reg [COL_WIDTH-1:0] col_pipe2, col_pipe3;
    
        reg [ROW_WIDTH-1:0] row_pipe0, row_pipe1;
        reg [ROW_WIDTH-1:0] row_pipe2, row_pipe3;
    
        always @(posedge aclk) begin
            if (!aresetn) begin
                col_pipe0 <= 0;
                col_pipe1 <= 0;
                col_pipe2 <= 0;
                col_pipe3 <= 0;
    
                row_pipe0 <= 0;
                row_pipe1 <= 0;
                row_pipe2 <= 0;
                row_pipe3 <= 0;
            end
            else begin
                if (input_transfer) begin
                    col_pipe0 <= current_col;
                    row_pipe0 <= current_row;
                end
    
                col_pipe1 <= col_pipe0;
                col_pipe2 <= col_pipe1;
                col_pipe3 <= col_pipe2;
    
                row_pipe1 <= row_pipe0;
                row_pipe2 <= row_pipe1;
                row_pipe3 <= row_pipe2;
            end
        end
    
        // -------------------------------------------------
        // OUTPUT FIFO
        // -------------------------------------------------
    
        reg [7:0] data_fifo [0:FIFO_DEPTH-1];
        reg       last_fifo [0:FIFO_DEPTH-1];
    
        reg [PTR_WIDTH-1:0] write_ptr;
        reg [PTR_WIDTH-1:0] read_ptr;
    
        reg [COUNT_WIDTH-1:0] fifo_count;
    
        wire fifo_push = sobel_valid;
    
        wire fifo_pop =
            m_axis_tvalid && m_axis_tready;
    
        assign s_axis_tready =
            aresetn && (fifo_count < FIFO_LIMIT);
    
        assign m_axis_tvalid =
            (fifo_count != 0);
    
        assign m_axis_tdata =
            m_axis_tvalid ? data_fifo[read_ptr] : 8'd0;
    
        assign m_axis_tlast =
            m_axis_tvalid ? last_fifo[read_ptr] : 1'b0;
    
        // -------------------------------------------------
        // FIFO WRITE / READ
        // -------------------------------------------------
    
        always @(posedge aclk) begin
            if (!aresetn) begin
                write_ptr <= 0;
                read_ptr  <= 0;
                fifo_count <= 0;
            end
            else begin
    
                if (fifo_push) begin
                    data_fifo[write_ptr] <= sobel_edge;
    
                    // Assert TLAST only on the final
                    // valid Sobel pixel of the frame.
                    last_fifo[write_ptr] <=
                        (row_pipe3 == IMG_HEIGHT-1) &&
                        (col_pipe3 == IMG_WIDTH-1);
    
                    write_ptr <= write_ptr + 1'b1;
                end
    
                if (fifo_pop)
                    read_ptr <= read_ptr + 1'b1;
    
                case ({fifo_push, fifo_pop})
                    2'b10:
                        fifo_count <= fifo_count + 1'b1;
    
                    2'b01:
                        fifo_count <= fifo_count - 1'b1;
    
                    default:
                        fifo_count <= fifo_count;
                endcase
            end
        end
    
    endmodule
