//+------------------------------------------------------------------+
//|            TradingBot627_OneChart_V34.mq5                        |
//|     EMA Crossover Slope + Pullback Strategy - V34                |
//|   Fast/Slow EMA + Angle Filter + Pullback Re-entries             |
//+------------------------------------------------------------------+
#property copyright "TradingBot627 - V34 EMA Slope + Pullback"
#property link      "TradingBot627.pro"
#property version   "34.0"
#property description "EMA Crossover Slope + Pullback Re-entry Strategy"
#property description "Auto-Panel | 0=DISABLE Risk Features | Daily Reset=StartTime"
#property description "Continuous Trailing: Activation→Breakeven→Step"

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\AccountInfo.mqh>
#include <Trade\OrderInfo.mqh>
#include <Trade\HistoryOrderInfo.mqh>
#include <Trade\DealInfo.mqh>

//+------------------------------------------------------------------+
//| ENUMS                                                            |
//+------------------------------------------------------------------+
enum EPullbackCount
{
    PB_1 = 1, // 1 Pullback Trade
    PB_2 = 2, // 2 Pullback Trades
    PB_3 = 3  // 3 Pullback Trades
};

//+------------------------------------------------------------------+
//| INPUT PARAMETERS                                                 |
//+------------------------------------------------------------------+

input group "=== DAILY RESET & TRADING HOURS ==="
input bool     IncludeFloatingPnL = true;       // Include floating P&L in calculations
input string   StartTradingTime  = "03:00";     // Start trading time (HH:MM) + Daily Reset
input string   StopTradingTime   = "23:30";     // Stop trading time (HH:MM)

input group "=== FUNDED ACCOUNT PROTECTION ==="
input int      DailyProfitTarget        = 700;  // Daily profit target $ (0=DISABLE)
input int      DailyLossLimit           = 100;  // Daily loss limit $ (0=DISABLE)
input int      MaxOpenPositions         = 2;    // Maximum total open positions
input int      MaxFloatingLoss          = 50;   // Maximum floating loss $ (0=DISABLE)
input int      MaxFloatingProfit        = 30;   // Maximum floating profit $ (0=DISABLE)
input int      MaxMarginUsage           = 50;   // Maximum margin usage % (0=DISABLE)
input int      MinutesDelayBetweenTrades= 10;   // Minutes between trades (anti-HFT)

input group "=== STRATEGY PARAMETERS ==="
input int      FastEMA_Period               = 20;    // Fast EMA Period
input int      SlowEMA_Period               = 40;    // Slow EMA Period
input int      CrossoverSlopeThreshold      = 30;    // EMA Crossover Slope Threshold (degrees)
input bool     CloseOppositeTradesPerSymbol  = true;  // Close Opposite Trades Per Symbol

input group "=== EMA PULLBACK TRADE ==="
input bool           EnableEMAPullback    = true;   // Enable EMA Pullback Trading
input EPullbackCount MaxPullbackTrades    = PB_1;   // Max Pullback Trades Per Trend (1/2/3)

input group "=== RISK & TRAILING STOP ==="
input double   FixedLot                = 0.01;  // Fixed lot size
input double   TargetProfit            = 50.0;  // Target Profit $ (0=DISABLE)
input double   StopLoss                = 5.0;   // Stop Loss $ (0=DISABLE)
input double   TrailingStopActivation  = 2.0;   // Trailing Stop Activation $ (0=disable)
input double   BreakevenSLAmount       = 2.0;   // Breakeven SL amount $
input double   TrailingStopStep        = 1.0;   // Trailing Stop Step $ (0=disable)

input group "=== SYMBOL LOSS PROTECTION ==="
input int      MaxConsecutiveLosses = 3;        // Max losses before pause
input int      SymbolPauseHours    = 1;         // Pause duration (hours)
input bool     EnableSymbolPause   = true;      // Enable symbol pause system

input group "=== PANEL SETTINGS ==="
input bool     ShowPerformancePanel = true;     // Enable/Disable panel

input group "=== MASTER SYMBOL CONTROLS ==="
input bool     TestCurrentSymbolOnly = true;    // Test current symbol only (backtest)
input bool     EnableForexPairs = true;         // Enable ALL Forex Pairs
input bool     EnableCrypto     = true;         // Enable ALL Crypto
input bool     EnableIndices    = true;         // Enable ALL Indices
input bool     EnableMetals     = true;         // Enable ALL Metals

input group "=== FOREX MAJOR AND MINOR PAIRS ==="
input bool     Trade_AUDUSD = true;
input bool     Trade_CHFJPY = true;
input bool     Trade_EURNZD = true;
input bool     Trade_EURUSD = true;
input bool     Trade_GBPJPY = true;
input bool     Trade_GBPNZD = true;
input bool     Trade_USDCAD = true;
input bool     Trade_USDJPY = true;

input group "=== METALS ==="
input bool     Trade_XAGUSD = true;             // Silver
input bool     Trade_XAUUSD = true;             // Gold

input group "=== CRYPTO ==="
input bool     Trade_ADAUSD = true;
input bool     Trade_BNBUSD = true;
input bool     Trade_BTCUSD = true;
input bool     Trade_DOTUSD = true;
input bool     Trade_ETHUSD = true;
input bool     Trade_LTCUSD = true;
input bool     Trade_SOLUSD = true;
input bool     Trade_XMRUSD = true;
input bool     Trade_XRPUSD = true;

input group "=== INDICES ==="
input bool     Trade_AUS200 = true;             // Australia 200
input bool     Trade_GER30  = true;             // Germany 30
input bool     Trade_HKIND  = true;             // Hong Kong Index
input bool     Trade_UK100  = true;             // UK 100
input bool     Trade_US100  = true;             // NASDAQ 100

input group "=== BACKTESTING ==="
input int      BacktestCandleLimit = 400;       // Candle limit (reduces PC load)

input group "=== SYSTEM SETTINGS ==="
input int      MagicNumber = 123456789;         // Magic Number

//+------------------------------------------------------------------+
//| CONSTANTS                                                        |
//+------------------------------------------------------------------+
#define SLOPE_SCALE_FACTOR  10.0
#define ATR_PERIOD          14

//+------------------------------------------------------------------+
//| STRUCTURES                                                       |
//+------------------------------------------------------------------+
struct OneChartSymbol
{
    string   name;
    string   brokerSymbol;
    bool     enabled;
    bool     available;
    bool     tradingPaused;
    datetime pauseUntil;

    int      fastEMA_handle;
    int      slowEMA_handle;
    int      atr_handle;

    int      consecutiveLosses;
    int      totalTrades;
    int      winningTrades;
    double   totalProfit;
    double   winRate;
    datetime lastTradeTime;
    int      symbolType;

    datetime lastBullishCross;
    datetime lastBearishCross;

    int      trendDirection;
    bool     crossoverEntryTaken;
    int      pullbacksTaken;
    int      pullbackState;
    datetime lastPullbackEntryBar;
    double   crossoverAngle;
    datetime lastNewBar;
};

struct DayPerf
{
    string day;
    int    trades;
    int    wins;
    double pnl;
};

//+------------------------------------------------------------------+
//| GLOBAL VARIABLES                                                 |
//+------------------------------------------------------------------+
int  g_MagicNumber   = 0;
bool trailingEnabled = false;

CTrade         m_trade;
CPositionInfo  m_position;
CAccountInfo   m_account;

OneChartSymbol symbols[100];
int activeSymbols = 0;

double   dailyStartBalance        = 0.0;
double   currentDailyProfit       = 0.0;
double   currentDailyLoss         = 0.0;
double   totalFloatingPnL         = 0.0;
bool     dailyTargetReached       = false;
bool     dailyLossLimitReached    = false;
bool     emergencyStopActive      = false;
bool     floatingProfitLimitReached = false;
int      totalOpenPositions       = 0;
datetime lastTradeTime            = 0;
datetime lastDailyReset           = 0;

int g_resetHour   = 3;
int g_resetMinute = 0;

string panelName    = "OneChartPanel";
bool   panelCreated = false;
double overallWinRate  = 0.0;
int    totalTradesAll  = 0;
int    totalWinsAll    = 0;
double totalProfitAll  = 0.0;
ulong  lastPanelTsUs   = 0;

int g_panelX      = 8;
int g_panelY      = 20;
int g_panelW      = 500;
int g_panelH      = 700;
int g_fontSize    = 9;
int g_lineHeight  = 16;

DayPerf week[7];

// Track how many positions are actively being trailed
int g_trailingActiveCount = 0;

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
    string dayNames[7] = {"Monday","Tuesday","Wednesday","Thursday","Friday","Saturday","Sunday"};
    for(int d = 0; d < 7; d++)
    {
        week[d].day    = dayNames[d];
        week[d].trades = 0;
        week[d].wins   = 0;
        week[d].pnl    = 0.0;
    }

    if(MagicNumber == 0)
    {
        long accNum = AccountInfoInteger(ACCOUNT_LOGIN);
        g_MagicNumber = (int)(accNum % 999999);
        if(g_MagicNumber == 0) g_MagicNumber = 627627;
    }
    else
        g_MagicNumber = MagicNumber;

    trailingEnabled = (TrailingStopActivation > 0);

    string resetParts[];
    if(StringSplit(StartTradingTime, ':', resetParts) >= 2)
    {
        g_resetHour   = (int)StringToInteger(resetParts[0]);
        g_resetMinute = (int)StringToInteger(resetParts[1]);
    }

    dailyStartBalance = m_account.Balance();
    lastDailyReset    = TimeCurrent();

    InitializeOneChartSymbols();
    if(activeSymbols == 0)
    {
        Print("❌ No symbols available on this broker!");
        return INIT_FAILED;
    }

    if(!InitializeIndicators())
    {
        Print("❌ Failed to initialize indicators");
        return INIT_FAILED;
    }

    m_trade.SetExpertMagicNumber(g_MagicNumber);
    m_trade.SetMarginMode();
    m_trade.SetTypeFillingBySymbol(_Symbol);

    LoadWeeklyPerformance();

    if(MQLInfoInteger(MQL_TESTER))
        SetupBacktesting();

    if(ShowPerformancePanel && (!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE)))
        CreatePerformancePanel();

    Print("═══════════════════════════════════════════════");
    Print("🎯 FUNDED ACCOUNT BOT V34 — EMA SLOPE + PULLBACK");
    Print("📊 Account: ", AccountInfoInteger(ACCOUNT_LOGIN), " | Magic: ", g_MagicNumber);
    Print("📊 Managing ", activeSymbols, " symbols on chart TF: ", EnumToString(Period()));
    Print("⚙️ Fast EMA(", FastEMA_Period, ") / Slow EMA(", SlowEMA_Period, ")");
    Print("📐 Crossover Slope Threshold: ", CrossoverSlopeThreshold, "°");

    if(EnableEMAPullback)
        Print("🔄 EMA Pullback: ENABLED — Max ", (int)MaxPullbackTrades, " pullback trades per trend");
    else
        Print("🔄 EMA Pullback: DISABLED");

    Print("🔄 Close Opposite Per Symbol: ", CloseOppositeTradesPerSymbol ? "ON" : "OFF");

    string tpS = TargetProfit > 0 ? "$" + DoubleToString(TargetProfit, 1) : "OFF";
    string slS = StopLoss > 0     ? "$" + DoubleToString(StopLoss, 1)     : "OFF";
    Print("💰 Lot: ", FixedLot, " | TP: ", tpS, " | SL: ", slS);

    if(trailingEnabled)
    {
        Print("🚀 TRAILING: Activate=$", DoubleToString(TrailingStopActivation, 1),
              " → BE Lock=$", DoubleToString(BreakevenSLAmount, 1),
              " → Step=$", DoubleToString(TrailingStopStep, 1));

        if(BreakevenSLAmount > TrailingStopActivation)
            Print("⚠️ WARNING: BreakevenSL($", DoubleToString(BreakevenSLAmount,1),
                  ") > Activation($", DoubleToString(TrailingStopActivation,1), ")");
    }
    else
        Print("⚠️ TRAILING STOP: DISABLED (Activation=0)");

    Print("🕐 Hours: ", StartTradingTime, " - ", StopTradingTime, " | Daily Reset: ", StartTradingTime);
    Print("💰 Target: $", DailyProfitTarget, (DailyProfitTarget == 0 ? " (OFF)" : ""),
          " | Loss: $", DailyLossLimit, (DailyLossLimit == 0 ? " (OFF)" : ""));
    Print("═══════════════════════════════════════════════");

    return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Backtesting setup                                                |
//+------------------------------------------------------------------+
void SetupBacktesting()
{
    ChartSetInteger(0, CHART_AUTOSCROLL, false);
    ChartSetInteger(0, CHART_SHIFT, false);
    ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
    ChartSetInteger(0, CHART_COLOR_CANDLE_BULL, clrGreen);
    ChartSetInteger(0, CHART_COLOR_CANDLE_BEAR, clrRed);
    ChartSetInteger(0, CHART_COLOR_CHART_UP, clrGreen);
    ChartSetInteger(0, CHART_COLOR_CHART_DOWN, clrRed);

    int totalBars = iBars(_Symbol, PERIOD_CURRENT);
    int startBar  = MathMax(0, totalBars - BacktestCandleLimit);
    ChartSetInteger(0, CHART_FIRST_VISIBLE_BAR, startBar);
    Print("📊 Backtest mode: candle limit = ", BacktestCandleLimit);
}

//+------------------------------------------------------------------+
//| Initialize symbols                                               |
//+------------------------------------------------------------------+
void InitializeOneChartSymbols()
{
    activeSymbols = 0;

    if(TestCurrentSymbolOnly)
    {
        AddOneChartSymbol(_Symbol, 0);
        Print("📊 Mode: Current Symbol Only — ", _Symbol);
        return;
    }

    if(EnableForexPairs)
    {
        if(Trade_AUDUSD) AddOneChartSymbol("AUDUSD", 0);
        if(Trade_CHFJPY) AddOneChartSymbol("CHFJPY", 1);
        if(Trade_EURNZD) AddOneChartSymbol("EURNZD", 1);
        if(Trade_EURUSD) AddOneChartSymbol("EURUSD", 0);
        if(Trade_GBPJPY) AddOneChartSymbol("GBPJPY", 1);
        if(Trade_GBPNZD) AddOneChartSymbol("GBPNZD", 1);
        if(Trade_USDCAD) AddOneChartSymbol("USDCAD", 0);
        if(Trade_USDJPY) AddOneChartSymbol("USDJPY", 0);
    }
    if(EnableMetals)
    {
        if(Trade_XAGUSD) AddOneChartSymbol("XAGUSD", 2);
        if(Trade_XAUUSD) AddOneChartSymbol("XAUUSD", 2);
    }
    if(EnableCrypto)
    {
        if(Trade_ADAUSD) AddOneChartSymbol("ADAUSD", 3);
        if(Trade_BNBUSD) AddOneChartSymbol("BNBUSD", 3);
        if(Trade_BTCUSD) AddOneChartSymbol("BTCUSD", 3);
        if(Trade_DOTUSD) AddOneChartSymbol("DOTUSD", 3);
        if(Trade_ETHUSD) AddOneChartSymbol("ETHUSD", 3);
        if(Trade_LTCUSD) AddOneChartSymbol("LTCUSD", 3);
        if(Trade_SOLUSD) AddOneChartSymbol("SOLUSD", 3);
        if(Trade_XMRUSD) AddOneChartSymbol("XMRUSD", 3);
        if(Trade_XRPUSD) AddOneChartSymbol("XRPUSD", 3);
    }
    if(EnableIndices)
    {
        if(Trade_AUS200) AddOneChartSymbol("AUS200", 4);
        if(Trade_GER30)  AddOneChartSymbol("GER30", 4);
        if(Trade_HKIND)  AddOneChartSymbol("HKIND", 4);
        if(Trade_UK100)  AddOneChartSymbol("UK100", 4);
        if(Trade_US100)  AddOneChartSymbol("US100", 4);
    }
}

//+------------------------------------------------------------------+
//| Add symbol                                                       |
//+------------------------------------------------------------------+
void AddOneChartSymbol(string baseName, int symbolType)
{
    if(activeSymbols >= 100) return;

    string brokerSymbol = FindBrokerSymbol(baseName);
    if(brokerSymbol == "")
    {
        Print("⚠️ Symbol not found: ", baseName);
        return;
    }

    int idx = activeSymbols;
    symbols[idx].name               = baseName;
    symbols[idx].brokerSymbol       = brokerSymbol;
    symbols[idx].enabled            = true;
    symbols[idx].available          = true;
    symbols[idx].tradingPaused      = false;
    symbols[idx].pauseUntil         = 0;
    symbols[idx].fastEMA_handle     = INVALID_HANDLE;
    symbols[idx].slowEMA_handle     = INVALID_HANDLE;
    symbols[idx].atr_handle         = INVALID_HANDLE;
    symbols[idx].consecutiveLosses  = 0;
    symbols[idx].totalTrades        = 0;
    symbols[idx].winningTrades      = 0;
    symbols[idx].totalProfit        = 0.0;
    symbols[idx].winRate            = 0.0;
    symbols[idx].lastTradeTime      = 0;
    symbols[idx].symbolType         = symbolType;
    symbols[idx].lastBullishCross   = 0;
    symbols[idx].lastBearishCross   = 0;
    symbols[idx].trendDirection     = 0;
    symbols[idx].crossoverEntryTaken= false;
    symbols[idx].pullbacksTaken     = 0;
    symbols[idx].pullbackState      = 0;
    symbols[idx].lastPullbackEntryBar = 0;
    symbols[idx].crossoverAngle     = 0.0;
    symbols[idx].lastNewBar         = 0;

    Print("✅ Added: ", baseName, " → ", brokerSymbol);
    activeSymbols++;
}

//+------------------------------------------------------------------+
//| Find broker symbol                                               |
//+------------------------------------------------------------------+
string FindBrokerSymbol(string baseName)
{
    string upperBase = baseName;
    StringToUpper(upperBase);

    if(SymbolSelect(baseName, true)) return baseName;

    string suffixes[] = {".r","r",".m","m",".c","c",".pro","pro",".ecn","ecn",
                         ".raw","raw",".cash","Cash",".ae","ae",".std","std",
                         ".i","i",".micro",".mini",".cad","cad",""};
    for(int i = 0; i < ArraySize(suffixes); i++)
    {
        string test1 = baseName + suffixes[i];
        if(SymbolSelect(test1, true)) return test1;
        string test2 = upperBase + suffixes[i];
        if(SymbolSelect(test2, true)) return test2;
    }

    if(baseName == "US100"  && SymbolSelect("NAS100", true))  return "NAS100";
    if(baseName == "GER30"  && SymbolSelect("DAX30", true))   return "DAX30";
    if(baseName == "UK100"  && SymbolSelect("FTSE100", true)) return "FTSE100";
    if(baseName == "XAUUSD" && SymbolSelect("GOLD", true))    return "GOLD";
    if(baseName == "XAGUSD" && SymbolSelect("SILVER", true))  return "SILVER";

    int total = SymbolsTotal(true);
    for(int i = 0; i < total; i++)
    {
        string sym = SymbolName(i, true);
        string upperSym = sym;
        StringToUpper(upperSym);
        if(StringFind(upperSym, upperBase) == 0)
        {
            if(SymbolSelect(sym, true))
            {
                Print("🔍 Matched: ", baseName, " → ", sym);
                return sym;
            }
        }
    }

    Print("❌ No match for: ", baseName);
    return "";
}

//+------------------------------------------------------------------+
//| Initialize indicators — both EMAs + ATR on chart timeframe       |
//+------------------------------------------------------------------+
bool InitializeIndicators()
{
    for(int i = 0; i < activeSymbols; i++)
    {
        string sym = symbols[i].brokerSymbol;
        symbols[i].fastEMA_handle = iMA(sym, PERIOD_CURRENT, FastEMA_Period, 0, MODE_EMA, PRICE_CLOSE);
        symbols[i].slowEMA_handle = iMA(sym, PERIOD_CURRENT, SlowEMA_Period, 0, MODE_EMA, PRICE_CLOSE);
        symbols[i].atr_handle     = iATR(sym, PERIOD_CURRENT, ATR_PERIOD);

        if(symbols[i].fastEMA_handle == INVALID_HANDLE ||
           symbols[i].slowEMA_handle == INVALID_HANDLE ||
           symbols[i].atr_handle     == INVALID_HANDLE)
        {
            Print("❌ Indicator failed: ", sym);
            return false;
        }
    }
    return true;
}

//+------------------------------------------------------------------+
//| Load weekly performance                                          |
//+------------------------------------------------------------------+
void LoadWeeklyPerformance()
{
    for(int d = 0; d < 7; d++)
    {
        week[d].trades = 0;
        week[d].wins   = 0;
        week[d].pnl    = 0.0;
    }

    MqlDateTime tm;
    TimeToStruct(TimeCurrent(), tm);
    int daysFromMon = tm.day_of_week - 1;
    if(daysFromMon < 0) daysFromMon = 6;
    datetime weekStart = TimeCurrent() - daysFromMon * 86400 - tm.hour * 3600 - tm.min * 60 - tm.sec;

    HistorySelect(weekStart, TimeCurrent() + 86400);
    int total = HistoryDealsTotal();
    for(int i = 0; i < total; i++)
    {
        ulong ticket = HistoryDealGetTicket(i);
        if(ticket > 0 && HistoryDealGetInteger(ticket, DEAL_MAGIC) == g_MagicNumber)
        {
            double profit = HistoryDealGetDouble(ticket, DEAL_PROFIT);
            datetime dtime = (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
            TimeToStruct(dtime, tm);
            int dow = tm.day_of_week - 1;
            if(dow >= 0 && dow < 7)
            {
                week[dow].trades++;
                if(profit > 0) week[dow].wins++;
                week[dow].pnl += profit;
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Recalculate panel dimensions                                     |
//+------------------------------------------------------------------+
void RecalcPanelDimensions()
{
    int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
    int chartH = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
    if(chartW < 100) chartW = 800;
    if(chartH < 100) chartH = 600;

    g_panelW = MathMax(380, MathMin(680, (int)(chartW * 0.46)));
    g_panelX = 8;
    g_panelY = 20;

    if(chartH >= 1200)      { g_fontSize = 10; g_lineHeight = 19; }
    else if(chartH >= 900)  { g_fontSize = 9;  g_lineHeight = 17; }
    else if(chartH >= 700)  { g_fontSize = 8;  g_lineHeight = 15; }
    else                    { g_fontSize = 7;  g_lineHeight = 13; }
}

//+------------------------------------------------------------------+
//| Create panel background                                          |
//+------------------------------------------------------------------+
void CreatePerformancePanel()
{
    ObjectDelete(0, panelName);
    RecalcPanelDimensions();

    if(ObjectCreate(0, panelName, OBJ_RECTANGLE_LABEL, 0, 0, 0))
    {
        ObjectSetInteger(0, panelName, OBJPROP_XDISTANCE, g_panelX);
        ObjectSetInteger(0, panelName, OBJPROP_YDISTANCE, g_panelY);
        ObjectSetInteger(0, panelName, OBJPROP_XSIZE, g_panelW);
        ObjectSetInteger(0, panelName, OBJPROP_YSIZE, 400);
        ObjectSetInteger(0, panelName, OBJPROP_BGCOLOR, C'15,15,22');
        ObjectSetInteger(0, panelName, OBJPROP_BORDER_COLOR, C'55,55,65');
        ObjectSetInteger(0, panelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
        ObjectSetInteger(0, panelName, OBJPROP_STYLE, STYLE_SOLID);
        ObjectSetInteger(0, panelName, OBJPROP_WIDTH, 1);
        ObjectSetInteger(0, panelName, OBJPROP_BACK, false);
        ObjectSetInteger(0, panelName, OBJPROP_SELECTABLE, false);
        ObjectSetInteger(0, panelName, OBJPROP_HIDDEN, true);
        panelCreated = true;
    }
}

//+------------------------------------------------------------------+
//| Create panel text label — WITH COLOR SUPPORT                     |
//+------------------------------------------------------------------+
void CreatePanelText(string text, int lineNumber, int fontSize, bool bold, color clr = clrWhite)
{
    string obj = panelName + "_t_" + IntegerToString(lineNumber);
    ObjectDelete(0, obj);
    if(ObjectCreate(0, obj, OBJ_LABEL, 0, 0, 0))
    {
        ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, g_panelX + 10);
        ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, g_panelY + 10 + lineNumber * g_lineHeight);
        ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
        ObjectSetInteger(0, obj, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
        ObjectSetString(0, obj, OBJPROP_TEXT, text);
        ObjectSetString(0, obj, OBJPROP_FONT, bold ? "Arial Bold" : "Arial");
        ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, fontSize);
        ObjectSetInteger(0, obj, OBJPROP_COLOR, clr);
        ObjectSetInteger(0, obj, OBJPROP_BACK, false);
        ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
        ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
    }
}

//+------------------------------------------------------------------+
//| Create panel column label — for aligned weekly table             |
//+------------------------------------------------------------------+
void CreatePanelCol(int lineNumber, int colIndex, string text, int fontSize, bool bold, color clr)
{
    int colOffset = 0;
    switch(colIndex)
    {
        case 0: colOffset = 0;                break;  // Day
        case 1: colOffset = g_fontSize * 10;  break;  // Trades
        case 2: colOffset = g_fontSize * 19;  break;  // WR
        case 3: colOffset = g_fontSize * 28;  break;  // PnL
        default: return;
    }

    string obj = panelName + "_c_" + IntegerToString(lineNumber) + "_" + IntegerToString(colIndex);
    ObjectDelete(0, obj);
    if(ObjectCreate(0, obj, OBJ_LABEL, 0, 0, 0))
    {
        ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, g_panelX + 10 + colOffset);
        ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, g_panelY + 10 + lineNumber * g_lineHeight);
        ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
        ObjectSetInteger(0, obj, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
        ObjectSetString(0, obj, OBJPROP_TEXT, text);
        ObjectSetString(0, obj, OBJPROP_FONT, bold ? "Arial Bold" : "Arial");
        ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, fontSize);
        ObjectSetInteger(0, obj, OBJPROP_COLOR, clr);
        ObjectSetInteger(0, obj, OBJPROP_BACK, false);
        ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
        ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
    }
}

//+------------------------------------------------------------------+
//| Clean all panel objects (text + columns)                         |
//+------------------------------------------------------------------+
void CleanPanelObjects()
{
    for(int i = 0; i < 200; i++)
        ObjectDelete(0, panelName + "_t_" + IntegerToString(i));

    for(int r = 0; r < 60; r++)
        for(int c = 0; c < 4; c++)
            ObjectDelete(0, panelName + "_c_" + IntegerToString(r) + "_" + IntegerToString(c));
}

//+------------------------------------------------------------------+
//| Throttled panel update (~500 ms)                                 |
//+------------------------------------------------------------------+
void TryUpdatePanelThrottled()
{
    if(!ShowPerformancePanel || !panelCreated) return;
    ulong nowUs = GetMicrosecondCount();
    if(nowUs - lastPanelTsUs < 500000) return;
    lastPanelTsUs = nowUs;
    UpdatePerformancePanel();
}

//+------------------------------------------------------------------+
//| Full panel update — MATCHES V33 SCREENSHOT STYLE                 |
//+------------------------------------------------------------------+
void UpdatePerformancePanel()
{
    if(!ShowPerformancePanel || !panelCreated) return;

    CleanPanelObjects();

    RecalcPanelDimensions();
    ObjectSetInteger(0, panelName, OBJPROP_XDISTANCE, g_panelX);
    ObjectSetInteger(0, panelName, OBJPROP_YDISTANCE, g_panelY);
    ObjectSetInteger(0, panelName, OBJPROP_XSIZE, g_panelW);

    double totalPnL = currentDailyProfit - currentDailyLoss;
    if(IncludeFloatingPnL) totalPnL += totalFloatingPnL;

    int ln = 0;
    int fs = g_fontSize;

    // ═══════════════════════════════════════════
    //  HEADER SECTION
    // ═══════════════════════════════════════════
    CreatePanelText("🎯  FUNDED BOT V34 — EMA SLOPE + PULLBACK", ln++, fs + 2, true, clrWhite);

    CreatePanelText("Account: " + IntegerToString((int)AccountInfoInteger(ACCOUNT_LOGIN)) +
                    "    Magic: " + IntegerToString(g_MagicNumber), ln++, fs, false, clrWhite);

    CreatePanelText("TF: " + EnumToString(Period()) + " | EMA(" +
                    IntegerToString(FastEMA_Period) + "/" + IntegerToString(SlowEMA_Period) +
                    ") | Slope>=" + IntegerToString(CrossoverSlopeThreshold) + "°", ln++, fs, false, clrWhite);

    // TP / SL / Lot
    string tpS = TargetProfit > 0 ? "$" + DoubleToString(TargetProfit, 1) : "OFF";
    string slS = StopLoss > 0     ? "$" + DoubleToString(StopLoss, 1)     : "OFF";
    CreatePanelText("TP: " + tpS + "  |  SL: " + slS + "  |  Lot: " + DoubleToString(FixedLot, 2), ln++, fs, false, clrWhite);

    // Pullback info
    if(EnableEMAPullback)
        CreatePanelText("🔄 PULLBACK: ON — Max " + IntegerToString((int)MaxPullbackTrades) + " per trend", ln++, fs, false, clrWhite);
    else
        CreatePanelText("🔄 PULLBACK: OFF", ln++, fs, false, clrWhite);

    // Trailing info
    if(trailingEnabled)
        CreatePanelText("🚀 TRAIL: Act $" + DoubleToString(TrailingStopActivation, 1) +
                        "  |  BE $" + DoubleToString(BreakevenSLAmount, 1) +
                        "  |  Step $" + DoubleToString(TrailingStopStep, 1), ln++, fs, false, clrWhite);
    else
        CreatePanelText("❌ TRAILING: DISABLED", ln++, fs, false, clrWhite);

    CreatePanelText("Hours: " + StartTradingTime + " – " + StopTradingTime +
                    "  |  Reset: " + StartTradingTime, ln++, fs, false, clrWhite);

    CreatePanelText("─────────────────────────────────────────", ln++, fs - 1, false, C'55,55,65');

    // ═══════════════════════════════════════════
    //  P&L & STATUS SECTION
    // ═══════════════════════════════════════════
    color pnlColor = totalPnL >= 0 ? clrLime : clrRed;
    CreatePanelText("Daily P&L: $" + DoubleToString(totalPnL, 2) +
                    "    Float: $" + DoubleToString(totalFloatingPnL, 2), ln++, fs + 1, true, pnlColor);

    CreatePanelText("Positions: " + IntegerToString(totalOpenPositions) + "/" +
                    IntegerToString(MaxOpenPositions) +
                    "  |  WR: " + DoubleToString(overallWinRate, 1) + "%  |  Trades: " +
                    IntegerToString(totalTradesAll), ln++, fs + 1, true, clrLime);

    CreatePanelText("FX(" + (EnableForexPairs ? "ON" : "OFF") + ")  Metal(" +
                    (EnableMetals ? "ON" : "OFF") + ")  Crypto(" +
                    (EnableCrypto ? "ON" : "OFF") + ")  Index(" +
                    (EnableIndices ? "ON" : "OFF") + ")", ln++, fs, false, clrWhite);

    // Status line
    string status = "ACTIVE";
    if(dailyTargetReached)         status = "🎯 TARGET REACHED";
    else if(dailyLossLimitReached) status = "🛑 LOSS LIMIT — WAIT RESET";
    else if(emergencyStopActive)   status = "🚨 EMERGENCY STOP";
    else if(trailingEnabled)       status += " — TRAILING";
    CreatePanelText("Status: " + status, ln++, fs + 1, true, clrWhite);

    CreatePanelText("Time: " + TimeToString(TimeCurrent(), TIME_MINUTES), ln++, fs, false, clrWhite);

    int actCnt = 0;
    for(int i = 0; i < activeSymbols; i++)
    {
        if(!symbols[i].tradingPaused) actCnt++;
    }
    CreatePanelText("Active: " + IntegerToString(actCnt) + "/" + IntegerToString(activeSymbols) +
                    "  |  Trailing: " + IntegerToString(g_trailingActiveCount), ln++, fs, true, clrWhite);

    CreatePanelText("─────────────────────────────────────────", ln++, fs - 1, false, C'55,55,65');

    // ═══════════════════════════════════════════
    //  SYMBOLS SECTION — colored by P/L
    // ═══════════════════════════════════════════
    CreatePanelText("SYMBOLS:", ln++, fs + 1, true, clrWhite);

    for(int i = 0; i < activeSymbols; i++)
    {
        string st = symbols[i].tradingPaused ? "⏸" : "✅";
        color symColor = symbols[i].totalProfit >= 0 ? clrLime : clrRed;

        CreatePanelText(st + "  " + symbols[i].name +
                        "  |  P/L: " + DoubleToString(symbols[i].totalProfit, 2) +
                        "  |  WR: " + DoubleToString(symbols[i].winRate, 1) + "%",
                        ln++, fs, false, symColor);
    }

    color totalColor = totalProfitAll >= 0 ? clrLime : clrRed;
    CreatePanelText("Total P/L: $" + DoubleToString(totalProfitAll, 2), ln++, fs + 1, true, totalColor);

    CreatePanelText("─────────────────────────────────────────", ln++, fs - 1, false, C'55,55,65');

    // ═══════════════════════════════════════════
    //  WEEKLY TABLE — column-aligned
    // ═══════════════════════════════════════════
    CreatePanelText("WEEKLY:", ln++, fs + 1, true, clrWhite);

    // Column headers
    CreatePanelCol(ln, 0, "Day",    fs, true, clrWhite);
    CreatePanelCol(ln, 1, "Trades", fs, true, clrWhite);
    CreatePanelCol(ln, 2, "WR",     fs, true, clrWhite);
    CreatePanelCol(ln, 3, "PnL",    fs, true, clrWhite);
    ln++;

    // Day rows
    for(int d = 0; d < 7; d++)
    {
        double wr = (week[d].trades > 0) ? (double)week[d].wins / week[d].trades * 100.0 : 0.0;
        color dayColor = clrWhite;
        if(week[d].pnl > 0) dayColor = clrLime;
        else if(week[d].pnl < 0) dayColor = clrRed;

        CreatePanelCol(ln, 0, StringSubstr(week[d].day, 0, 3),        fs, false, dayColor);
        CreatePanelCol(ln, 1, IntegerToString(week[d].trades),         fs, false, dayColor);
        CreatePanelCol(ln, 2, DoubleToString(wr, 1) + "%",            fs, false, dayColor);
        CreatePanelCol(ln, 3, DoubleToString(week[d].pnl, 2),         fs, false, dayColor);
        ln++;
    }

    // ═══════════════════════════════════════════
    //  RESIZE PANEL TO FIT CONTENT
    // ═══════════════════════════════════════════
    int chartH = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
    if(chartH < 100) chartH = 600;
    int panelH = MathMin((ln + 1) * g_lineHeight + 30, chartH - 40);
    ObjectSetInteger(0, panelName, OBJPROP_YSIZE, panelH);

    ChartRedraw();
}

//+------------------------------------------------------------------+
//| TICK FUNCTION                                                    |
//+------------------------------------------------------------------+
void OnTick()
{
    if(!IsTradingTime()) return;

    CheckDailyReset();
    UpdateAccountStatus();

    if(CheckDailyLimits())    { TryUpdatePanelThrottled(); return; }
    if(emergencyStopActive)   { TryUpdatePanelThrottled(); return; }
    if(CheckFloatingLimits()) { TryUpdatePanelThrottled(); return; }
    if(CheckMarginSafety())   { TryUpdatePanelThrottled(); return; }

    // Manage continuous trailing on every tick
    if(trailingEnabled) ManageContinuousTrailing();

    // Process symbols for crossover + pullback
    for(int i = 0; i < activeSymbols; i++)
    {
        if(symbols[i].enabled && symbols[i].available)
            ProcessSymbol(i);
    }

    TryUpdatePanelThrottled();
}

//+------------------------------------------------------------------+
//| CONTINUOUS TRAILING STOP — STATELESS                             |
//|                                                                  |
//|  1. When profit >= TrailingStopActivation:                       |
//|     → Move SL to lock BreakevenSLAmount                         |
//|                                                                  |
//|  2. For every additional TrailingStopStep of profit:             |
//|     → Move SL up by one step                                    |
//|                                                                  |
//|  Example (Activation=$2, BE=$2, Step=$1):                        |
//|     Profit $2.0 → SL locks $2                                   |
//|     Profit $3.0 → SL locks $3                                   |
//|     Profit $4.0 → SL locks $4                                   |
//|     ...continues stepping up with price                          |
//|                                                                  |
//|  SL only moves in favorable direction — never pulled back.       |
//+------------------------------------------------------------------+
void ManageContinuousTrailing()
{
    g_trailingActiveCount = 0;

    for(int p = PositionsTotal() - 1; p >= 0; p--)
    {
        if(!m_position.SelectByIndex(p)) continue;
        if(m_position.Magic() != g_MagicNumber) continue;

        double entryPrice    = m_position.PriceOpen();
        double currentSL     = m_position.StopLoss();
        double currentTP     = m_position.TakeProfit();
        double currentProfit = m_position.Profit();
        double volume        = m_position.Volume();
        bool   isBuy         = (m_position.PositionType() == POSITION_TYPE_BUY);
        string sym           = m_position.Symbol();
        ulong  ticket        = m_position.Ticket();

        // Not yet at activation level
        if(currentProfit < TrailingStopActivation) continue;

        g_trailingActiveCount++;

        // ── Calculate lock amount ──
        double lockAmount = BreakevenSLAmount;

        if(TrailingStopStep > 0)
        {
            // How much profit above activation?
            double extraProfit = currentProfit - TrailingStopActivation;

            // How many full steps?
            int steps = (int)MathFloor(extraProfit / TrailingStopStep);
            if(steps > 0)
                lockAmount = BreakevenSLAmount + steps * TrailingStopStep;
        }

        // ── Calculate the SL price that locks this dollar amount ──
        double newSL = CalculatePriceFromDollarRisk(sym, entryPrice, lockAmount, volume, isBuy);

        // ── Only move SL if it improves (never pull back) ──
        if(IsValidTrailingUpdate(isBuy, newSL, currentSL))
        {
            if(m_trade.PositionModify(ticket, newSL, currentTP))
            {
                Print("🚀 TRAIL: ", sym, " #", ticket,
                      " | Lock=$", DoubleToString(lockAmount, 1),
                      " | Profit=$", DoubleToString(currentProfit, 2),
                      " | SL→", DoubleToString(newSL, (int)SymbolInfoInteger(sym, SYMBOL_DIGITS)));
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Check if trailing SL update is an improvement                    |
//+------------------------------------------------------------------+
bool IsValidTrailingUpdate(bool isBuy, double newSL, double currentSL)
{
    if(isBuy)  return (newSL > currentSL || currentSL == 0);
    else       return (newSL < currentSL || currentSL == 0);
}

//+------------------------------------------------------------------+
//| Calculate crossover angle (ATR-normalised)                       |
//+------------------------------------------------------------------+
double CalculateCrossoverAngle(double &fastEMA[], double &slowEMA[], double atrValue)
{
    if(atrValue <= 0) return 0;

    double spread_current  = fastEMA[1] - slowEMA[1];
    double spread_previous = fastEMA[2] - slowEMA[2];
    double spread_change   = spread_current - spread_previous;

    double normalised = spread_change / atrValue;
    double angle = MathAbs(MathArctan(normalised * SLOPE_SCALE_FACTOR) * (180.0 / M_PI));

    return angle;
}

//+------------------------------------------------------------------+
//| Process single symbol — crossover + pullback logic               |
//+------------------------------------------------------------------+
void ProcessSymbol(int idx)
{
    if(IsSymbolPaused(idx)) return;

    string sym = symbols[idx].brokerSymbol;

    // ── New-bar gate ──
    datetime currentBarTime = iTime(sym, PERIOD_CURRENT, 0);
    if(currentBarTime <= 0 || currentBarTime == symbols[idx].lastNewBar) return;
    symbols[idx].lastNewBar = currentBarTime;

    // ── Indicator buffers ──
    double fastEMA[4], slowEMA[4], atrBuf[4];
    if(CopyBuffer(symbols[idx].fastEMA_handle, 0, 0, 4, fastEMA) < 4) return;
    if(CopyBuffer(symbols[idx].slowEMA_handle, 0, 0, 4, slowEMA) < 4) return;
    if(CopyBuffer(symbols[idx].atr_handle,     0, 0, 4, atrBuf)  < 4) return;
    ArraySetAsSeries(fastEMA, true);
    ArraySetAsSeries(slowEMA, true);
    ArraySetAsSeries(atrBuf,  true);

    double close1 = iClose(sym, PERIOD_CURRENT, 1);
    double close2 = iClose(sym, PERIOD_CURRENT, 2);
    if(close1 <= 0 || close2 <= 0) return;

    double atrValue = atrBuf[1];
    if(atrValue <= 0) return;

    // ── Detect EMA crossovers ──
    bool bullishCross = (fastEMA[1] > slowEMA[1] && fastEMA[2] <= slowEMA[2]);
    bool bearishCross = (fastEMA[1] < slowEMA[1] && fastEMA[2] >= slowEMA[2]);

    datetime bar1Time = iTime(sym, PERIOD_CURRENT, 1);
    if(bullishCross && symbols[idx].lastBullishCross == bar1Time) bullishCross = false;
    if(bearishCross && symbols[idx].lastBearishCross == bar1Time) bearishCross = false;

    // ══════════════════════════════════════════════
    //  BULLISH CROSSOVER
    // ══════════════════════════════════════════════
    if(bullishCross)
    {
        symbols[idx].lastBullishCross = bar1Time;

        if(symbols[idx].trendDirection == -1)
        {
            symbols[idx].trendDirection = 0;
            symbols[idx].pullbackState  = 0;
        }

        if(CloseOppositeTradesPerSymbol)
            CloseSymbolPositions(idx, POSITION_TYPE_SELL);

        double angle = CalculateCrossoverAngle(fastEMA, slowEMA, atrValue);
        symbols[idx].crossoverAngle = angle;

        Print("🟢 ", sym, " — EMA Bullish Cross | Angle: ", DoubleToString(angle, 1), "°",
              (angle >= CrossoverSlopeThreshold ? " ✅ VALID" : " ❌ WEAK"));

        if(angle >= CrossoverSlopeThreshold)
        {
            symbols[idx].trendDirection      = 1;
            symbols[idx].pullbacksTaken      = 0;
            symbols[idx].pullbackState       = 0;
            symbols[idx].crossoverEntryTaken = false;

            if(CanOpenNewTrade(idx, false))
            {
                if(ExecuteTrade(idx, 1, "CROSS"))
                    symbols[idx].crossoverEntryTaken = true;
            }
        }
    }

    // ══════════════════════════════════════════════
    //  BEARISH CROSSOVER
    // ══════════════════════════════════════════════
    if(bearishCross)
    {
        symbols[idx].lastBearishCross = bar1Time;

        if(symbols[idx].trendDirection == 1)
        {
            symbols[idx].trendDirection = 0;
            symbols[idx].pullbackState  = 0;
        }

        if(CloseOppositeTradesPerSymbol)
            CloseSymbolPositions(idx, POSITION_TYPE_BUY);

        double angle = CalculateCrossoverAngle(fastEMA, slowEMA, atrValue);
        symbols[idx].crossoverAngle = angle;

        Print("🔴 ", sym, " — EMA Bearish Cross | Angle: ", DoubleToString(angle, 1), "°",
              (angle >= CrossoverSlopeThreshold ? " ✅ VALID" : " ❌ WEAK"));

        if(angle >= CrossoverSlopeThreshold)
        {
            symbols[idx].trendDirection      = -1;
            symbols[idx].pullbacksTaken      = 0;
            symbols[idx].pullbackState       = 0;
            symbols[idx].crossoverEntryTaken = false;

            if(CanOpenNewTrade(idx, false))
            {
                if(ExecuteTrade(idx, -1, "CROSS"))
                    symbols[idx].crossoverEntryTaken = true;
            }
        }
    }

    // ══════════════════════════════════════════════
    //  PULLBACK PROCESSING
    // ══════════════════════════════════════════════
    if(EnableEMAPullback && symbols[idx].trendDirection != 0)
        ProcessPullback(idx, fastEMA, slowEMA, close1, bar1Time);

    // ── Trend validation ──
    if(symbols[idx].trendDirection == 1 && fastEMA[1] < slowEMA[1])
    {
        symbols[idx].trendDirection = 0;
        symbols[idx].pullbackState  = 0;
    }
    if(symbols[idx].trendDirection == -1 && fastEMA[1] > slowEMA[1])
    {
        symbols[idx].trendDirection = 0;
        symbols[idx].pullbackState  = 0;
    }
}

//+------------------------------------------------------------------+
//| EMA Pullback State Machine                                       |
//|                                                                  |
//| BULLISH:                                                         |
//|   state 0 → price dips below FastEMA, stays above SlowEMA → 1   |
//|   state 1 → price closes back above FastEMA → PULLBACK BUY      |
//|   state 1 → price closes below SlowEMA → trend broken           |
//|                                                                  |
//| BEARISH: mirror logic                                            |
//+------------------------------------------------------------------+
void ProcessPullback(int idx, double &fastEMA[], double &slowEMA[],
                     double close1, datetime bar1Time)
{
    if(symbols[idx].pullbacksTaken >= (int)MaxPullbackTrades) return;
    if(bar1Time == symbols[idx].lastPullbackEntryBar) return;

    string sym = symbols[idx].brokerSymbol;

    // ── BULLISH TREND ──
    if(symbols[idx].trendDirection == 1)
    {
        if(symbols[idx].pullbackState == 0)
        {
            if(close1 < fastEMA[1] && close1 > slowEMA[1])
            {
                symbols[idx].pullbackState = 1;
                Print("🔄 ", sym, " — Bullish pullback detected (price between EMAs)");
            }
            else if(close1 < slowEMA[1])
            {
                symbols[idx].trendDirection = 0;
                symbols[idx].pullbackState  = 0;
                Print("❌ ", sym, " — Bullish trend broken (price < Slow EMA)");
            }
        }
        else if(symbols[idx].pullbackState == 1)
        {
            if(close1 >= fastEMA[1])
            {
                Print("🟢 ", sym, " — Pullback BUY #", symbols[idx].pullbacksTaken + 1,
                      " | Angle: ", DoubleToString(symbols[idx].crossoverAngle, 1), "°");

                if(CanOpenNewTrade(idx, true))
                {
                    if(ExecuteTrade(idx, 1, "PB" + IntegerToString(symbols[idx].pullbacksTaken + 1)))
                    {
                        symbols[idx].pullbacksTaken++;
                        symbols[idx].lastPullbackEntryBar = bar1Time;
                    }
                }
                symbols[idx].pullbackState = 0;
            }
            else if(close1 < slowEMA[1])
            {
                symbols[idx].trendDirection = 0;
                symbols[idx].pullbackState  = 0;
                Print("❌ ", sym, " — Bullish trend broken during pullback");
            }
        }
    }

    // ── BEARISH TREND ──
    else if(symbols[idx].trendDirection == -1)
    {
        if(symbols[idx].pullbackState == 0)
        {
            if(close1 > fastEMA[1] && close1 < slowEMA[1])
            {
                symbols[idx].pullbackState = 1;
                Print("🔄 ", sym, " — Bearish pullback detected (price between EMAs)");
            }
            else if(close1 > slowEMA[1])
            {
                symbols[idx].trendDirection = 0;
                symbols[idx].pullbackState  = 0;
                Print("❌ ", sym, " — Bearish trend broken (price > Slow EMA)");
            }
        }
        else if(symbols[idx].pullbackState == 1)
        {
            if(close1 <= fastEMA[1])
            {
                Print("🔴 ", sym, " — Pullback SELL #", symbols[idx].pullbacksTaken + 1,
                      " | Angle: ", DoubleToString(symbols[idx].crossoverAngle, 1), "°");

                if(CanOpenNewTrade(idx, true))
                {
                    if(ExecuteTrade(idx, -1, "PB" + IntegerToString(symbols[idx].pullbacksTaken + 1)))
                    {
                        symbols[idx].pullbacksTaken++;
                        symbols[idx].lastPullbackEntryBar = bar1Time;
                    }
                }
                symbols[idx].pullbackState = 0;
            }
            else if(close1 > slowEMA[1])
            {
                symbols[idx].trendDirection = 0;
                symbols[idx].pullbackState  = 0;
                Print("❌ ", sym, " — Bearish trend broken during pullback");
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Can we open a new trade?                                         |
//+------------------------------------------------------------------+
bool CanOpenNewTrade(int idx, bool isPullback = false)
{
    if(totalOpenPositions >= MaxOpenPositions) return false;

    if(!isPullback)
    {
        if(TimeCurrent() - lastTradeTime < MinutesDelayBetweenTrades * 60) return false;
        if(TimeCurrent() - symbols[idx].lastTradeTime < MinutesDelayBetweenTrades * 60) return false;
    }

    if(!CheckPreTradeMargin(symbols[idx].brokerSymbol, FixedLot)) return false;
    return true;
}

//+------------------------------------------------------------------+
//| Close positions of a given type for a specific symbol            |
//+------------------------------------------------------------------+
void CloseSymbolPositions(int idx, ENUM_POSITION_TYPE posType)
{
    string sym = symbols[idx].brokerSymbol;
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(m_position.SelectByIndex(i) &&
           m_position.Magic()        == g_MagicNumber &&
           m_position.Symbol()       == sym &&
           m_position.PositionType() == posType)
        {
            m_trade.PositionClose(m_position.Ticket());
            Print("🔄 Closed opposite ", (posType == POSITION_TYPE_BUY ? "BUY" : "SELL"), ": ", sym);
        }
    }
}

//+------------------------------------------------------------------+
//| Execute trade — returns true on success                          |
//+------------------------------------------------------------------+
bool ExecuteTrade(int idx, int signal, string tradeType)
{
    string sym = symbols[idx].brokerSymbol;
    double ask = SymbolInfoDouble(sym, SYMBOL_ASK);
    double bid = SymbolInfoDouble(sym, SYMBOL_BID);

    double lotSize = FixedLot;
    double minLot  = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
    double maxLot  = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
    if(minLot == 0) minLot = 0.01;
    if(maxLot == 0) maxLot = 100.0;
    lotSize = MathMax(minLot, MathMin(maxLot, lotSize));

    if(!CheckPreTradeMargin(sym, lotSize)) return false;

    bool   isBuy     = (signal > 0);
    double entryPrice = isBuy ? ask : bid;

    // SL / TP from dollar inputs (0 = disabled)
    double slPrice = 0, tpPrice = 0;
    if(StopLoss > 0)
        slPrice = CalculatePriceFromDollarRisk(sym, entryPrice, -StopLoss, lotSize, isBuy);
    if(TargetProfit > 0)
        tpPrice = CalculatePriceFromDollarRisk(sym, entryPrice, TargetProfit, lotSize, isBuy);

    // Build comment
    string comment = (isBuy ? "BUY" : "SELL") + "-V34-" + tradeType;
    if(TargetProfit > 0) comment += " TP:$" + DoubleToString(TargetProfit, 1);
    if(StopLoss > 0)     comment += " SL:$" + DoubleToString(StopLoss, 1);

    bool success = false;
    if(isBuy)
        success = m_trade.Buy(lotSize, sym, ask, slPrice, tpPrice, comment);
    else
        success = m_trade.Sell(lotSize, sym, bid, slPrice, tpPrice, comment);

    if(success)
    {
        symbols[idx].lastTradeTime = TimeCurrent();
        symbols[idx].totalTrades++;
        lastTradeTime = TimeCurrent();

        string tpInfo = TargetProfit > 0 ? "$" + DoubleToString(TargetProfit, 1) : "OFF";
        string slInfo = StopLoss > 0     ? "$" + DoubleToString(StopLoss, 1)     : "OFF";
        string trInfo = trailingEnabled ? " | TRAIL:Act=$" + DoubleToString(TrailingStopActivation, 1) : "";

        Print("✅ ", (isBuy ? "BUY" : "SELL"), " [", tradeType, "]: ", sym,
              " @ ", NormalizeDouble(entryPrice, 5),
              " | TP:", tpInfo, " | SL:", slInfo, trInfo,
              " | Angle:", DoubleToString(symbols[idx].crossoverAngle, 1), "°");
        return true;
    }
    else
    {
        Print("❌ Trade failed: ", sym, " [", tradeType, "] | Error: ", GetLastError());
        return false;
    }
}

//+------------------------------------------------------------------+
//| Calculate price from dollar risk                                 |
//+------------------------------------------------------------------+
double CalculatePriceFromDollarRisk(string symbol, double entryPrice,
                                     double dollarAmount, double lotSize, bool forBuy)
{
    double tickValue = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
    double tickSize  = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);

    if(tickValue == 0 || tickSize == 0 || lotSize == 0) return 0;

    double priceDiff = dollarAmount / (lotSize * tickValue / tickSize);
    int    digits    = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);

    if(forBuy)
        return NormalizeDouble(entryPrice + priceDiff, digits);
    else
        return NormalizeDouble(entryPrice - priceDiff, digits);
}

//+------------------------------------------------------------------+
//| Trading time check                                               |
//+------------------------------------------------------------------+
bool IsTradingTime()
{
    string startParts[], stopParts[];
    if(StringSplit(StartTradingTime, ':', startParts) < 2) return true;
    if(StringSplit(StopTradingTime, ':', stopParts) < 2)   return true;

    int startH = (int)StringToInteger(startParts[0]);
    int startM = (int)StringToInteger(startParts[1]);
    int stopH  = (int)StringToInteger(stopParts[0]);
    int stopM  = (int)StringToInteger(stopParts[1]);

    MqlDateTime tm;
    TimeToStruct(TimeTradeServer(), tm);

    int curMin   = tm.hour * 60 + tm.min;
    int startMin = startH * 60 + startM;
    int stopMin  = stopH * 60 + stopM;

    if(startMin == stopMin) return true;

    if(startMin < stopMin)
        return (curMin >= startMin && curMin < stopMin);
    else
        return (curMin >= startMin || curMin < stopMin);
}

//+------------------------------------------------------------------+
//| Update account status                                            |
//+------------------------------------------------------------------+
void UpdateAccountStatus()
{
    double currentBalance = m_account.Balance();
    double pnl = currentBalance - dailyStartBalance;
    currentDailyProfit = MathMax(0.0, pnl);
    currentDailyLoss   = MathMax(0.0, -pnl);

    totalFloatingPnL   = 0.0;
    totalOpenPositions = 0;

    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(m_position.SelectByIndex(i) && m_position.Magic() == g_MagicNumber)
        {
            totalFloatingPnL += m_position.Profit();
            totalOpenPositions++;
        }
    }

    UpdateOverallPerformance();
}

//+------------------------------------------------------------------+
//| Update overall performance stats                                 |
//+------------------------------------------------------------------+
void UpdateOverallPerformance()
{
    totalTradesAll = 0;
    totalWinsAll   = 0;
    totalProfitAll = 0.0;

    for(int i = 0; i < activeSymbols; i++)
    {
        totalTradesAll += symbols[i].totalTrades;
        totalWinsAll   += symbols[i].winningTrades;
        totalProfitAll += symbols[i].totalProfit;

        if(symbols[i].totalTrades > 0)
            symbols[i].winRate = (double)symbols[i].winningTrades / symbols[i].totalTrades * 100.0;
    }

    if(totalTradesAll > 0)
        overallWinRate = (double)totalWinsAll / totalTradesAll * 100.0;
}

//+------------------------------------------------------------------+
//| Check daily limits                                               |
//+------------------------------------------------------------------+
bool CheckDailyLimits()
{
    double totalPnL = currentDailyProfit - currentDailyLoss;
    if(IncludeFloatingPnL) totalPnL += totalFloatingPnL;

    if(DailyProfitTarget > 0 && totalPnL >= DailyProfitTarget && !dailyTargetReached)
    {
        dailyTargetReached = true;
        CloseAllPositions("DAILY TARGET $" + IntegerToString(DailyProfitTarget) + " ACHIEVED");
        Print("🎯 DAILY TARGET REACHED! P&L: $", NormalizeDouble(totalPnL, 2));
        return true;
    }

    if(DailyLossLimit > 0 && totalPnL <= -(double)DailyLossLimit && !dailyLossLimitReached)
    {
        dailyLossLimitReached = true;
        CloseAllPositions("DAILY LOSS LIMIT $" + IntegerToString(DailyLossLimit) + " HIT");
        Print("🛑 DAILY LOSS LIMIT! P&L: $", NormalizeDouble(totalPnL, 2));
        return true;
    }

    return ((DailyProfitTarget > 0 && dailyTargetReached) || (DailyLossLimit > 0 && dailyLossLimitReached));
}

//+------------------------------------------------------------------+
//| Check floating limits                                            |
//+------------------------------------------------------------------+
bool CheckFloatingLimits()
{
    if(MaxFloatingLoss > 0 && totalFloatingPnL <= -(double)MaxFloatingLoss && !emergencyStopActive)
    {
        emergencyStopActive = true;
        CloseAllPositions("FLOATING LOSS $" + IntegerToString(MaxFloatingLoss));
        Print("🚨 FLOATING LOSS LIMIT: $", NormalizeDouble(totalFloatingPnL, 2));
        return true;
    }

    if(MaxFloatingProfit > 0 && totalFloatingPnL >= (double)MaxFloatingProfit && !floatingProfitLimitReached)
    {
        floatingProfitLimitReached = true;
        CloseAllPositions("FLOATING PROFIT $" + IntegerToString(MaxFloatingProfit));
        Print("💰 FLOATING PROFIT LIMIT: $", NormalizeDouble(totalFloatingPnL, 2));
        return true;
    }

    if(MaxFloatingProfit > 0 && floatingProfitLimitReached && totalFloatingPnL < MaxFloatingProfit * 0.8)
    {
        floatingProfitLimitReached = false;
        Print("✅ Floating profit limit reset");
    }

    return false;
}

//+------------------------------------------------------------------+
//| Post-trade margin safety check                                   |
//+------------------------------------------------------------------+
bool CheckMarginSafety()
{
    if(MaxMarginUsage == 0) return false;

    double equity = m_account.Equity();
    double margin = m_account.Margin();
    if(equity > 0 && margin > 0)
    {
        double marginPct = (margin / equity) * 100.0;
        if(marginPct > (double)MaxMarginUsage && !emergencyStopActive)
        {
            emergencyStopActive = true;
            CloseAllPositions("MARGIN " + DoubleToString(marginPct, 1) + "% > " + IntegerToString(MaxMarginUsage) + "%");
            Print("🚨 MARGIN LIMIT: ", NormalizeDouble(marginPct, 1), "% exceeded ", MaxMarginUsage, "%");
            return true;
        }
    }
    return false;
}

//+------------------------------------------------------------------+
//| Pre-trade margin check                                           |
//+------------------------------------------------------------------+
bool CheckPreTradeMargin(string symbol, double lotSize)
{
    if(MaxMarginUsage == 0) return true;

    double equity      = m_account.Equity();
    double currentMarg = m_account.Margin();
    if(equity <= 0) return false;

    double reqMargin = 0;
    double price     = SymbolInfoDouble(symbol, SYMBOL_ASK);
    if(!OrderCalcMargin(ORDER_TYPE_BUY, symbol, lotSize, price, reqMargin))
        return true;

    double afterPct = ((currentMarg + reqMargin) / equity) * 100.0;
    if(afterPct > (double)MaxMarginUsage)
    {
        Print("⚠️ Margin rejected: ", symbol, " | Would be ",
              NormalizeDouble(afterPct, 1), "% > ", MaxMarginUsage, "%");
        return false;
    }
    return true;
}

//+------------------------------------------------------------------+
//| Check if symbol is paused                                        |
//+------------------------------------------------------------------+
bool IsSymbolPaused(int idx)
{
    if(!symbols[idx].tradingPaused) return false;

    if(TimeCurrent() > symbols[idx].pauseUntil)
    {
        symbols[idx].tradingPaused     = false;
        symbols[idx].consecutiveLosses = 0;
        return false;
    }
    return true;
}

//+------------------------------------------------------------------+
//| Close all positions                                              |
//+------------------------------------------------------------------+
void CloseAllPositions(string reason)
{
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(m_position.SelectByIndex(i) && m_position.Magic() == g_MagicNumber)
            m_trade.PositionClose(m_position.Ticket());
    }

    for(int i = 0; i < activeSymbols; i++)
    {
        symbols[i].trendDirection      = 0;
        symbols[i].pullbackState       = 0;
        symbols[i].pullbacksTaken      = 0;
        symbols[i].crossoverEntryTaken = false;
    }

    Print("🛑 All positions closed: ", reason);
}

//+------------------------------------------------------------------+
//| Daily reset                                                      |
//+------------------------------------------------------------------+
void CheckDailyReset()
{
    MqlDateTime curTime, resetDT;
    TimeToStruct(TimeCurrent(), curTime);
    TimeToStruct(lastDailyReset, resetDT);

    bool isNewDay = (curTime.day != resetDT.day || curTime.mon != resetDT.mon || curTime.year != resetDT.year);
    int curMin   = curTime.hour * 60 + curTime.min;
    int resetMin = g_resetHour * 60 + g_resetMinute;

    if(isNewDay && curMin >= resetMin)
    {
        dailyStartBalance          = m_account.Balance();
        currentDailyProfit         = 0.0;
        currentDailyLoss           = 0.0;
        dailyTargetReached         = false;
        dailyLossLimitReached      = false;
        emergencyStopActive        = false;
        floatingProfitLimitReached = false;
        lastDailyReset             = TimeCurrent();

        for(int i = 0; i < activeSymbols; i++)
        {
            symbols[i].tradingPaused     = false;
            symbols[i].consecutiveLosses = 0;
        }

        LoadWeeklyPerformance();
        Print("🔄 DAILY RESET at ", StartTradingTime,
              " — New session started | Balance: $", NormalizeDouble(dailyStartBalance, 2));
    }
}

//+------------------------------------------------------------------+
//| Symbol type name                                                 |
//+------------------------------------------------------------------+
string GetSymbolTypeName(int symbolType)
{
    switch(symbolType)
    {
        case 0: return "FX-Major";
        case 1: return "FX-Minor";
        case 2: return "Metal";
        case 3: return "Crypto";
        case 4: return "Index";
        default: return "Unknown";
    }
}

//+------------------------------------------------------------------+
//| Trade transaction                                                |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction& trans,
                        const MqlTradeRequest& request,
                        const MqlTradeResult& result)
{
    if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;

    ulong deal_ticket = trans.deal;
    if(!HistoryDealSelect(deal_ticket)) return;
    if(HistoryDealGetInteger(deal_ticket, DEAL_MAGIC) != g_MagicNumber) return;

    double profit     = HistoryDealGetDouble(deal_ticket, DEAL_PROFIT);
    string dealSymbol = HistoryDealGetString(deal_ticket, DEAL_SYMBOL);

    int sIdx = -1;
    for(int i = 0; i < activeSymbols; i++)
    {
        if(symbols[i].brokerSymbol == dealSymbol) { sIdx = i; break; }
    }

    if(sIdx != -1)
    {
        symbols[sIdx].totalProfit += profit;

        if(profit > 0)
        {
            symbols[sIdx].winningTrades++;
            symbols[sIdx].consecutiveLosses = 0;
            Print("✅ WIN: ", symbols[sIdx].name, " +$", NormalizeDouble(profit, 2));
        }
        else if(profit < 0)
        {
            symbols[sIdx].consecutiveLosses++;
            Print("📉 LOSS: ", symbols[sIdx].name, " -$", NormalizeDouble(MathAbs(profit), 2));

            if(EnableSymbolPause && symbols[sIdx].consecutiveLosses >= MaxConsecutiveLosses)
            {
                symbols[sIdx].tradingPaused = true;
                symbols[sIdx].pauseUntil    = TimeCurrent() + SymbolPauseHours * 3600;
                Print("⏸️ PAUSED: ", symbols[sIdx].name, " for ", SymbolPauseHours, "h after ",
                      MaxConsecutiveLosses, " losses");
            }
        }

        if(symbols[sIdx].totalTrades > 0)
            symbols[sIdx].winRate = (double)symbols[sIdx].winningTrades / symbols[sIdx].totalTrades * 100.0;
    }

    // Weekly stats
    MqlDateTime dt;
    datetime dtime = (datetime)HistoryDealGetInteger(deal_ticket, DEAL_TIME);
    TimeToStruct(dtime, dt);
    int dow = dt.day_of_week - 1;
    if(dow >= 0 && dow < 7)
    {
        week[dow].trades++;
        if(profit > 0) week[dow].wins++;
        week[dow].pnl += profit;
    }

    UpdateAccountStatus();
}

//+------------------------------------------------------------------+
//| Deinitialization                                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    ObjectDelete(0, panelName);
    CleanPanelObjects();

    for(int i = 0; i < activeSymbols; i++)
    {
        if(symbols[i].fastEMA_handle != INVALID_HANDLE) IndicatorRelease(symbols[i].fastEMA_handle);
        if(symbols[i].slowEMA_handle != INVALID_HANDLE) IndicatorRelease(symbols[i].slowEMA_handle);
        if(symbols[i].atr_handle     != INVALID_HANDLE) IndicatorRelease(symbols[i].atr_handle);
    }

    ChartRedraw();

    double totalPnL = currentDailyProfit - currentDailyLoss;
    if(IncludeFloatingPnL) totalPnL += totalFloatingPnL;

    Print("═══════════════════════════════════════════════");
    Print("🎯 Bot V34 deactivated — EMA SLOPE + PULLBACK");
    Print("📐 EMA(", FastEMA_Period, "/", SlowEMA_Period, ") | Slope>=", CrossoverSlopeThreshold, "°");
    Print("🔄 Pullback: ", EnableEMAPullback ? "ON (Max " + IntegerToString((int)MaxPullbackTrades) + ")" : "OFF");
    Print("💰 Final P&L: $", NormalizeDouble(totalPnL, 2));
    Print("🏆 Win rate: ", NormalizeDouble(overallWinRate, 1), "% (", totalTradesAll, " trades)");

    if(trailingEnabled)
        Print("🚀 Trailing: Act=$", DoubleToString(TrailingStopActivation, 1),
              " → BE=$", DoubleToString(BreakevenSLAmount, 1),
              " → Step=$", DoubleToString(TrailingStopStep, 1));
    else
        Print("⚠️ Trailing was DISABLED");

    Print("═══════════════════════════════════════════════");
}
//+------------------------------------------------------------------+