# FPGA-Based Sobel Edge Detection & Real-Time Object Detection

<p align="center">
  <strong>Hardware-Based Digital Image Processing Meets AI-Powered Computer Vision</strong>
</p>

<p align="center">
  <img src="Images/dashboard.png" width="90%" alt="FPGA Vision Dashboard"/>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/HDL-Verilog-blue"/>
  <img src="https://img.shields.io/badge/Platform-PYNQ--Z2-orange"/>
  <img src="https://img.shields.io/badge/FPGA-Zynq--7000-green"/>
  <img src="https://img.shields.io/badge/AI-YOLO-red"/>
  <img src="https://img.shields.io/badge/Language-Python-yellow"/>
  <img src="https://img.shields.io/badge/Domain-VLSI%20%7C%20Computer%20Vision-purple"/>
</p>

---

## 1. Project Overview

This project explores the integration of FPGA-based digital image processing and deep learning-based object detection in a computer vision system.

The system combines a custom Sobel edge detection architecture implemented using Verilog HDL with a real-time object detection pipeline developed using Python, OpenCV and YOLO.

The FPGA implementation targets the PYNQ-Z2 development board, based on the Xilinx Zynq-7000 SoC platform.

The project demonstrates how hardware-oriented image processing and software-based artificial intelligence can complement each other in real-time vision applications.

## 2. Project Objectives

- Design and implement a Sobel edge detection architecture using Verilog RTL.
- Explore hardware acceleration of image processing operations using FPGA.
- Implement real-time object detection using YOLO.
- Integrate image acquisition and visualization using Python and OpenCV.
- Explore FPGA and software-based computer vision processing.
- Develop a demonstrable computer vision platform with potential for further hardware-software co-design.

## 3. System Architecture

The project consists of two primary processing pipelines.

### A. FPGA-Based Sobel Edge Detection

The Sobel edge detection pipeline performs image processing using custom RTL logic.

**Processing stages:**

1. Image input
2. Grayscale conversion
3. Pixel neighbourhood processing
4. Sobel gradient calculation
5. Edge magnitude calculation
6. Thresholding
7. Edge visualization

The Sobel operator calculates horizontal and vertical intensity gradients using convolution kernels.

**Horizontal Sobel operator:**

```text
Gx = | -1   0  +1 |
     | -2   0  +2 |
     | -1   0  +1 |
```

**Vertical Sobel operator:**

```text
Gy = | -1  -2  -1 |
     |  0   0   0 |
     | +1  +2  +1 |
```

The resulting gradients are used to identify intensity changes and highlight edges in an image.

### B. AI-Based Object Detection

The object detection pipeline uses YOLO and OpenCV to process camera input.

**Processing stages:**

1. Live camera acquisition.
2. Frame preprocessing.
3. YOLO inference.
4. Object classification.
5. Bounding box generation.
6. Confidence score calculation.
7. Real-time visualization.

The detection pipeline identifies objects and displays their corresponding labels, bounding boxes and confidence scores.

## 4. Hardware Platform

| Component | Description |
|---|---|
| FPGA Board | PYNQ-Z2 |
| SoC | Xilinx Zynq-7000 |
| Programmable Logic | FPGA fabric |
| Processing System | ARM Cortex-A9 |
| Camera | Webcam / supported image source |

## 5. Technology Stack

| Category | Technologies |
|---|---|
| Hardware Description | Verilog HDL |
| FPGA Development | Xilinx Vivado |
| FPGA Platform | PYNQ-Z2 |
| Programming | Python |
| Computer Vision | OpenCV |
| Object Detection | YOLO |
| Image Processing | Sobel Operator |
| Hardware Architecture | RTL Design |

## 6. Key Features

- Custom Verilog RTL implementation of Sobel edge detection.
- FPGA-oriented digital image processing.
- AI-based object recognition using YOLO.
- Live camera input and frame processing.
- Bounding boxes and confidence-based object visualization.
- Side-by-side comparison of object detection and edge detection.
- Hardware-software co-design exploration.

## 7. Project Demonstration

### Object Detection Output

<!-- Add your actual object detection screenshot here -->

![Object Detection Output](Images/object_detection.png)

### Sobel Edge Detection Output

<!-- Add your actual FPGA Sobel output screenshot here -->

![Sobel Edge Detection Output](Images/sobel_output.png)

### System Dashboard

<!-- Add your dashboard screenshot here -->

![System Dashboard](Images/dashboard.png)

## 8. Repository Structure

```text
fpga-sobel-object-detection/
│
├── FPGA/
│   ├── RTL/
│   │   └── Verilog source files
│   │
│   └── Vivado/
│       └── FPGA project files
│
├── Object_Detection/
│   ├── detection.py
│   └── requirements.txt
│
├── Images/
│   ├── dashboard.png
│   ├── object_detection.png
│   └── sobel_output.png
│
├── Documentation/
│   └── system_architecture.pdf
│
├── README.md
├── .gitignore
└── LICENSE
```

*The directory structure can be adjusted to match the actual uploaded source files.*

## 9. Software Requirements

- Python 3.x
- OpenCV
- YOLO model and its required dependencies
- Xilinx Vivado
- PYNQ environment for FPGA deployment

## 10. Installation and Execution

### Step 1: Clone the repository

```bash
git clone https://github.com/itsmeGaurav07/fpga-sobel-object-detection.git
```

### Step 2: Navigate to the project

```bash
cd fpga-sobel-object-detection
```

### Step 3: Install Python dependencies

```bash
pip install -r Object_Detection/requirements.txt
```

### Step 4: Run the object detection application

```bash
python Object_Detection/detection.py
```

### Step 5: FPGA implementation

1. Open the corresponding Vivado project.
2. Add the Verilog RTL source files.
3. Configure the target PYNQ-Z2 FPGA device.
4. Run synthesis and implementation.
5. Generate the bitstream.
6. Deploy the FPGA design using the appropriate PYNQ workflow.

*Note: Update the commands and deployment instructions to match the actual source filenames and implementation workflow.*

## 11. Engineering Concepts Explored

This project provides practical exposure to:

- RTL Design and Digital Logic Design.
- FPGA Architecture and Implementation.
- Image Processing Algorithms.
- Convolution and Gradient Operators.
- Hardware-Software Co-Design.
- Deep Learning-Based Object Detection.
- Real-Time Computer Vision.

## 12. Future Enhancements

- Develop a fully integrated FPGA and AI processing pipeline.
- Explore hardware acceleration for additional image processing operations.
- Optimize Sobel processing for higher throughput.
- Implement AXI-based communication between processing modules.
- Explore FPGA-based object detection acceleration.
- Evaluate latency, throughput and hardware resource utilization.
- Extend the system towards intelligent edge vision applications.

## 13. Applications

Potential application areas include:

- Autonomous robotics.
- Intelligent surveillance.
- Industrial inspection.
- Edge computing.
- Smart transportation.
- Real-time machine vision.

## 14. Author

**Gaurav Sai**

B.Tech – Electronics and Communication Engineering

**Areas of Interest:**
- VLSI and RTL Design
- FPGA Development
- Digital System Design
- Embedded Systems
- Computer Vision
- Hardware Acceleration

GitHub: [@itsmeGaurav07](https://github.com/itsmeGaurav07)

LinkedIn: [Connect with me](https://www.linkedin.com/)

---

## 15. License

This project is licensed under the MIT License. See the LICENSE file for details.

---

<p align="center">
  <strong>Exploring the intersection of FPGA hardware design and intelligent computer vision.</strong>
</p>
