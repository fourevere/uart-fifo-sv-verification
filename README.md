# UART + FIFO SystemVerilog Verification

Verilog로 설계된 **UART RX/TX, FIFO, ASCII Decoder 및 통합 경로를 SystemVerilog 트랜잭션 기반 테스트벤치로 검증**한 프로젝트입니다. UVM 라이브러리 없이 transaction → generator → driver → monitor → scoreboard → environment 구조를 class/mailbox/event/randomize로 직접 구현하여, 파형을 눈으로 확인하는 방식에서 벗어나 expected/actual 자동 비교 검증 환경을 구축했습니다.

> 진행 기간: 2026.05.12 ~ 2026.05.18 · 개발: 정광근 ([@fourevere](https://github.com/fourevere))
> 상세 내용은 [완료 보고서(PDF)](docs/Final_Report.pdf) · [발표자료](docs/Presentation.pptx) 참고

이 프로젝트에서 직접 구현한 검증 구조는 이후 UVM 방법론 기반 프로젝트로 발전했습니다:
**[spi-uvm-verification](https://github.com/fourevere/spi-uvm-verification)** (SPI Master/Slave UVM 검증) → **[axi4-lite-soc-design](https://github.com/fourevere/axi4-lite-soc-design)** (AXI4-Lite SoC + GPIO IP UVM 검증)

---

## 1. 프로젝트 개요

| 구분 | 사양 |
|---|---|
| System Clock | 100 MHz |
| Baud Rate | 9600 bps, 8N1 (8 Data / No parity / 1 Stop), 16x oversampling |
| FIFO | Depth 16 byte, 8 bit data |
| 설계 언어 | Verilog (DUT) |
| 검증 언어 | SystemVerilog (class, mailbox, event, randomize) |
| 검증 도구 | Vivado Simulation |
| 검증 방식 | Directed test + Random transaction + Scoreboard 자동 비교 |

### 검증 대상 (DUT 6종)

단위 모듈 검증 후 통합 경로로 확장하는 bottom-up 검증을 수행했습니다.

| 검증 대상 | 검증 내용 |
|---|---|
| UART RX | rx serial 입력을 8bit `rx_data`로 복원, `rx_done` 발생 확인 |
| UART TX | `tx_start` 이후 `tx_busy`와 tx line 출력 순서(start → data LSB first → stop) 확인 |
| FIFO | push/pop 순서, full/empty 상태, reset 및 boundary 조건 확인 |
| ASCII Decoder | printable(0x20~0x7E) 문자와 command 문자(U/D/R/L/T/S/C/M) 판별 분리 확인 |
| **Pipeline** (통합) | UART RX → FIFO → ASCII Decoder 연결 타이밍 검증 |
| **Loopback** (통합) | RX 입력 → FIFO → TX 재출력의 end-to-end 데이터 일치성 검증 |

---

## 2. 검증 아키텍처

UVM을 사용하지 않고 그 기본 개념(transaction 기반 검증, 자극 생성·구동·관찰·판정의 분리)을 SystemVerilog로 직접 구현했습니다.

```
  ┌──────────────────────── environment ────────────────────────┐
  │                                                             │
  │  generator ──mailbox──► driver ──► DUT ──► monitor          │
  │      │                            (UART RX/TX,   │          │
  │      │ expected                    FIFO,         │ actual   │
  │      ▼                             Decoder, ...) ▼          │
  │      └────────────────► scoreboard ◄─────────────┘          │
  │                     (expected vs actual 자동 비교,           │
  │                      total / pass / fail count 집계)         │
  └─────────────────────────────────────────────────────────────┘
```

- **generator**: transaction(랜덤/directed 데이터)을 생성하여 mailbox로 driver에 전달
- **driver**: transaction을 DUT 입력 신호(serial bit stream, push/pop 등)로 변환하여 인가
- **monitor**: DUT 출력을 관찰 — UART TX는 tx line을 bit 단위로 재샘플링하여 `compare_data` 복원
- **scoreboard**: expected queue와 actual 값을 비교하여 transaction별 PASS/FAIL 판정 및 집계

### 모듈별 검증 포인트

- **UART RX**: start bit 감지 후 16x oversampling tick 기준 bit 중앙 샘플링 → `rx_done` 시점의 `rx_data`와 전송한 `send_data` 비교
- **UART TX**: monitor가 tx line에서 프레임을 역으로 복원한 `compare_data`와 원본 `tx_data` 비교 — TX FSM 상태 전환과 LSB first 순서를 함께 확인
- **FIFO**: reset / push_only(→full) / pop_only(→empty) / random push-pop 4개 시나리오. expected queue로 FIFO ordering 검증
- **ASCII Decoder**: command 문자 입력 시 해당 signal만 활성화, 일반 printable 문자는 command signal 미발생 — printable expected와 command expected를 분리 판정
- **Pipeline**: `rx_done`과 decoder valid 사이의 FIFO push/pop 지연을 고려하여 출력 안정 시점에 actual 수집
- **Loopback**: `send_data`(RX 입력) → FIFO → TX 재송신 → 복원한 `compare_data`의 end-to-end 일치 확인

---

## 3. 검증 결과

| 검증 항목 | 결과 |
|---|---|
| UART RX | `rx_done` 이후 `rx_data` == `send_data` 확인 ✅ |
| UART TX | tx line에서 복원한 `compare_data` == `tx_data` 확인 ✅ |
| FIFO | push/pop 순서와 full/empty 상태 정상 동작 확인 ✅ |
| ASCII Decoder | printable/command 신호와 signal_U~M이 expected와 일치 ✅ |
| Pipeline | UART 수신 데이터가 FIFO를 거쳐 Decoder 결과로 정상 변환 ✅ |
| Loopback | RX 입력 데이터와 TX 재출력 데이터 일치 ✅ |

---

## 4. 트러블슈팅

### ① UART 타이밍과 monitor 샘플링 시점
monitor가 bit 경계에 가까운 시점에서 tx line을 읽으면 `compare_data`가 기대값과 어긋날 수 있었습니다. BAUD_PERIOD와 16x oversampling 기준을 재검토하고 **안정된 tick 이후 bit 중앙에서 샘플링**하도록 조정하여 해결했습니다.

### ② FIFO 상태 조건과 command 판별 조건
empty 상태에서 pop 비교를 수행하면 유효하지 않은 `pop_data`가 비교될 수 있고, printable 문자를 command 문자와 같은 기준으로 처리하면 일반 문자도 제어 signal을 발생시킬 수 있었습니다. FIFO 검증에서 **empty flag와 expected queue 상태를 함께 확인**하고, Decoder 검증에서 **printable expected와 command expected를 분리**하여 해결했습니다.

---

## 5. 저장소 구조

```
├── rtl/                              # DUT (Verilog)
│   ├── uart.v                        #   UART RX/TX
│   ├── fifo_sv.sv                    #   FIFO (depth 16)
│   ├── ascii_decoder.v               #   ASCII Decoder (printable/command 판별)
│   ├── uart_ascii_top.v              #   RX-FIFO-Decoder Pipeline top
│   └── uart_loopback.v               #   RX-FIFO-TX Loopback top
├── tb/                               # SystemVerilog testbench
│   ├── tb_uart_rx_sv.sv              #   UART RX 단위 검증
│   ├── tb_uart_tx_sv.sv              #   UART TX 단위 검증
│   ├── tb_fifo_sv.sv                 #   FIFO 단위 검증
│   ├── tb_ascii_decoder_sv.sv        #   ASCII Decoder 단위 검증
│   ├── tb_uart_ascii_pipeline_sv.sv  #   Pipeline 통합 검증
│   └── tb_uart_fifo_loopback.sv      #   Loopback end-to-end 검증
└── docs/
    ├── Final_Report.pdf              # 완료 보고서 (16p)
    ├── Presentation.pptx             # 발표자료
    └── daily-logs/                   # 일일 개발 일지 (2026-05-12 ~ 05-18)
```

## 6. 실행 방법

Vivado에서 `rtl/`을 Design Sources, `tb/`를 Simulation Sources로 추가한 뒤, 검증할 testbench를 simulation top으로 지정하고 Run Simulation을 실행합니다. 각 테스트벤치는 종료 시 scoreboard가 transaction별 PASS/FAIL과 total/pass/fail count를 로그로 출력합니다.

---

## 7. 향후 개선 방향

- SystemVerilog Assertion(SVA) 추가 — FIFO overflow/underflow, `tx_busy` 중 중복 송신 즉시 검출
- Functional Coverage 적용 — command 문자별 입력 횟수, FIFO boundary 조건의 정량 확인
- Random seed 관리와 regression test 구조 도입으로 반복 검증 및 fail 재현성 확보

→ 이 개선 방향들은 후속 프로젝트 [spi-uvm-verification](https://github.com/fourevere/spi-uvm-verification)에서 UVM 방법론과 Functional Coverage 100% 달성으로 실제 구현되었습니다.
