# All-Symbols-Multi-Asset-EA
MT5 One-Chart Multi-Asset Expert Advisor featuring EMA trend-following, higher-timeframe confirmation, dollar-based risk management, trailing stops, symbol loss protection, funded-account controls, and performance monitoring.


# MT5 All Symbols Multi-Asset Expert Advisor

## Overview

**MT5 All Symbols Multi-Asset EA** is a MetaTrader 5 Expert Advisor designed to monitor and trade multiple financial instruments from a single chart using a trend-following strategy based on Exponential Moving Averages (EMA).

The EA combines lower-timeframe entry signals with higher-timeframe trend confirmation, automated position management, dollar-based Take Profit and Stop Loss settings, trailing stop functionality, and multiple risk-control features.

It also includes symbol-specific loss protection, trading-hour controls, daily profit and loss limits, margin usage restrictions, and a performance monitoring panel.

This project is part of a collection of **47 EA versions**. Initially, 5–10 selected versions may be uploaded for community testing, with additional versions potentially added later.

## Main Features

- Multi-symbol trading from a single chart
- EMA trend-following strategy
- Higher-timeframe trend confirmation
- Configurable lower and higher timeframes
- Automatic trade direction management
- Option to close opposite-direction trades
- Dollar-based Take Profit and Stop Loss
- Trailing Stop activation based on profit
- Breakeven Stop Loss adjustment
- Continuous trailing with configurable step size
- Maximum consecutive loss protection per symbol
- Automatic symbol pause after consecutive losses
- Daily profit target protection
- Daily loss limit protection
- Maximum floating loss control
- Maximum floating profit control
- Maximum open positions restriction
- Margin usage percentage limit
- Configurable trading hours
- Daily performance reset time
- Minimum delay between trades
- Forex, crypto, metals, and indices trading controls
- Performance monitoring panel
- Backtesting candle limit to help manage system resources

## Trading Strategy

The EA uses an EMA-based trend-following approach.

### Entry Logic

The EA uses a Fast EMA on the lower timeframe to identify potential entry signals.

A higher-timeframe EMA is used to determine the broader trend direction.

When higher-timeframe alignment is enabled, the EA requires the lower-timeframe signal to agree with the higher-timeframe trend before entering a trade.

### Strategy Settings

| Parameter | Default |
|---|---|
| Fast EMA Period | 20 |
| Higher-Timeframe EMA Period | 50 |
| Higher Timeframe | M5 |
| Lower Timeframe | M1 |
| Require HTF Alignment | Enabled |
| Close Opposite Trades | Enabled |

These settings can be adjusted according to the user's testing requirements.

## Supported Asset Categories

The EA includes configurable trading controls for the following instrument categories.

### Forex

Selected major and minor currency pairs include:

- AUDUSD
- CHFJPY
- EURNZD
- EURUSD
- GBPJPY
- GBPNZD
- USDCAD
- USDJPY

### Metals

- XAGUSD (Silver)
- XAUUSD (Gold)

### Cryptocurrencies

- ADAUSD
- BNBUSD
- BTCUSD
- DOTUSD
- ETHUSD
- LTCUSD
- SOLUSD
- XMRUSD
- XRPUSD

### Indices

- AUS200
- GER30
- HKIND
- UK100
- US100

**Note:** Actual symbol availability and naming depend on the broker. Broker suffixes, contract specifications, trading hours, and instrument availability should be checked before running the EA.

## Risk Management

The EA provides multiple configurable risk-control mechanisms.

### Dollar-Based Trade Management

| Parameter | Default |
|---|---:|
| Fixed Lot | 0.01 |
| Take Profit | $50 |
| Stop Loss | $5 |
| Trailing Stop Activation | $2 |
| Breakeven SL Amount | $2 |
| Trailing Stop Step | $1 |

### Funded Account Protection

| Parameter | Default |
|---|---:|
| Daily Profit Target | $700 |
| Daily Loss Limit | $100 |
| Maximum Open Positions | 2 |
| Maximum Floating Loss | $50 |
| Maximum Floating Profit | $30 |
| Maximum Margin Usage | 50% |
| Delay Between Trades | 10 minutes |

A value of zero disables the corresponding risk feature where supported by the EA's input logic.

These are configurable default values, not recommendations or guarantees of safe trading.

## Symbol Loss Protection

The EA can track consecutive losses for individual symbols.

When the configured consecutive-loss limit is reached, the affected symbol can be paused for a specified number of hours.

| Parameter | Default |
|---|---:|
| Maximum Consecutive Losses | 3 |
| Symbol Pause Duration | 1 hour |
| Enable Symbol Pause | Enabled |

This feature is designed to help prevent repeated trading on a symbol during a period of poor performance.

## Trading Hours and Daily Reset

The EA includes configurable trading hours and a daily reset time.

| Parameter | Default |
|---|---|
| Start Trading Time | 03:00 |
| Stop Trading Time | 23:30 |
| Include Floating PnL | Enabled |

The time settings use the terminal or broker server time. Confirm the broker's server-time offset before testing or live use.

## Performance Panel

The EA includes a chart-based performance panel intended to provide an overview of trading activity and performance.

The panel can be enabled or disabled through the EA settings.

## Backtesting

The EA includes a configurable candle limit to help control the amount of historical candle data processed during testing.

| Parameter | Default |
|---|---:|
| Backtest Candle Limit | 400 |
| Magic Number | 123456789 |

Recommended testing process:

1. Open MetaTrader 5 Strategy Tester.
2. Select the EA and desired trading instrument.
3. Configure the testing period and account conditions.
4. Test with broker-specific symbol names and specifications.
5. Review profitability, drawdown, trade frequency, margin usage, and risk controls.
6. Repeat testing across different market conditions.
7. Run forward tests on a demo account before considering live deployment.

## Installation

1. Download the `.mq5` source file or `.ex5` compiled file from this repository.
2. Open MetaTrader 5.
3. Select **File → Open Data Folder**.
4. Navigate to `MQL5 → Experts`.
5. Copy the EA file into the Experts folder.
6. If using the MQ5 source, open it in MetaEditor and compile it.
7. Restart MetaTrader 5 or refresh the Navigator panel.
8. Attach the EA to a chart.
9. Configure the trading instruments, strategy parameters, and risk controls.
10. Enable Algo Trading after reviewing all settings.

## Community Testing & Feedback

Feel free to download, test, and backtest this EA. If you find any bugs, weaknesses, performance issues, or areas for improvement, please share your feedback in the GitHub Issues or Discussions section.

The original MQ5 source code is included, so developers are welcome to review the logic and suggest improvements. If you make any modifications or optimizations, please share your ideas or submit a pull request with details of the changes.

I welcome constructive feedback, strategy improvements, risk management suggestions, and real backtesting results to help make this EA better.

**Please note:** This EA is experimental and has not been independently verified as profitable. Always test on a demo account before live trading.

## Disclaimer

This Expert Advisor is provided for educational, research, and testing purposes.

Automated trading involves substantial financial risk. Backtest results do not guarantee future performance, and execution conditions may differ between brokers.

The user is responsible for testing the EA, selecting appropriate risk settings, and verifying broker compatibility before using it on a live account.

No profitability or performance guarantees are provided.

## Developer & Contact

**Developer:** Parm Kumar  
**GitHub:** [parmkumar93](https://github.com/parmkumar93)  
**Website:** [mytradingkit.com](https://mytradingkit.com)  
**Email:** [PARMKUMAR93@GMAIL.COM](mailto:PARMKUMAR93@GMAIL.COM)
