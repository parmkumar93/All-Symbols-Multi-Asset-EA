//+------------------------------------------------------------------+
//|            TradingBot627_OneChart_V33.mq5                        |
//|          Simplified Trend Following Strategy - V33               |
//|   EMA + HTF Filter + Trailing Stop + Auto-Adjust Panel          |
//+------------------------------------------------------------------+
#property copyright "TradingBot627 - V33 Trailing Stop Edition"
#property link      "TradingBot627.pro"
#property version   "33.2"
#property description "Trend Following: Fast EMA + HTF EMA + Trailing Stop"
#property description "Auto-Panel | 0=DISABLE Risk Features | Daily Reset=StartTime"
#property description "Trailing: Activation → Breakeven → Continuous Step Trail"

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\AccountInfo.mqh>
#include <Trade\OrderInfo.mqh>
#include <Trade\HistoryOrderInfo.mqh>
#include <Trade\DealInfo.mqh>

//+------------------------------------------------------------------+
//| INPUT PARAMETERS                                                 |
//+------------------------------------------------------------------+

//--- Daily Reset & Trading Hours
input group "=== DAILY RESET & TRADING HOURS ==="
input bool     IncludeFloatingPnL = true;       // Include floating P&L in calculations
input string   StartTradingTime  = "03:00";     // Start trading time (HH:MM) + Daily Reset
input string   StopTradingTime   = "23:30";     // Stop trading time (HH:MM)

//--- Funded Account Protection (0 = DISABLE feature)
input group "=== FUNDED ACCOUNT PROTECTION ==="
input int      DailyProfitTarget        = 700;  // Daily profit target $ (0=DISABLE)
input int      DailyLossLimit           = 100;  // Daily loss limit $ (0=DISABLE)
input int      MaxOpenPositions         = 2;    // Maximum total open positions
input int      MaxFloatingLoss          = 50;   // Maximum floating loss $ (0=DISABLE)
input int      MaxFloatingProfit        = 30;   // Maximum floating profit $ (0=DISABLE)
input int      MaxMarginUsage           = 50;   // Maximum margin usage % (0=DISABLE)
input int      MinutesDelayBetweenTrades= 10;   // Minutes between trades (anti-HFT)

// Custom timeframe enum
enum ETimeFrame
{
    TF_CURRENT = PERIOD_CURRENT, // CURRENT
    TF_M1  = PERIOD_M1,         // 1 MIN
    TF_M5  = PERIOD_M5,         // 5 MIN
    TF_M15 = PERIOD_M15,        // 15 MIN
    TF_M30 = PERIOD_M30,        // 30 MIN
    TF_H1  = PERIOD_H1,         // 1 HOUR
    TF_H4  = PERIOD_H4,         // 4 HOUR
    TF_D1  = PERIOD_D1,         // 1 DAILY
    TF_W1  = PERIOD_W1          // 1 WEEK
};

//--- Strategy Parameters
input group "=== STRATEGY PARAMETERS ==="
input int        FastEMA_Period       = 20;     // Fast EMA period (10-30)
input int        HTF_EMA_Period       = 50;     // HTF EMA period (30-100)
input ETimeFrame HigherTF             = TF_M5;  // Higher timeframe (trend)
input ETimeFrame LowerTF              = TF_M1;  // Lower timeframe (entry)
input bool       RequireHTFAlignment  = true;   // Require HTF trend alignment
input bool       CloseOppositeTrades  = true;   // Close opposite direction trades

//--- Dollar-Based Risk & Trailing Stop
input group "=== RISK & TRAILING STOP ==="
input double   FixedLot               = 0.01;   // Fixed lot size
input double   TakeProfitDollar       = 50.0;   // Target Profit
input double   StopLossDollar         = 5.0;    // Stop Loss
input double   TrailingStopActivation = 2.0;    // Trailing Stop Activation (0=disable)
input double   BreakevenSLAmount      = 2.0;    // Breakeven SL amount
input double   TrailingStopStep       = 1.0;    // Trailing Stop Step (0=disable)

//--- Symbol Loss Protection
input group "=== SYMBOL LOSS PROTECTION ==="
input int      MaxConsecutiveLosses = 3;        // Max losses before pause
input int      SymbolPauseHours    = 1;         // Pause duration (hours)
input bool     EnableSymbolPause   = true;      // Enable symbol pause system

//--- Panel Settings
input group "=== PANEL SETTINGS ==="
input bool     ShowPerformancePanel = true;     // Enable/Disable panel

//--- Master Symbol Controls
input group "=== MASTER SYMBOL CONTROLS ==="
input bool     TestCurrentSymbolOnly = true;    // Test current symbol only (backtest)
input bool     EnableForexPairs = true;         // Enable ALL Forex Pairs
input bool     EnableCrypto     = true;         // Enable ALL Crypto
input bool     EnableIndices    = true;         // Enable ALL Indices
input bool     EnableMetals     = true;         // Enable ALL Metals

//--- Forex Major and Minor Pairs
input group "=== FOREX MAJOR AND MINOR PAIRS ==="
input bool     Trade_AUDUSD = true;
input bool     Trade_CHFJPY = true;
input bool     Trade_EURNZD = true;
input bool     Trade_EURUSD = true;
input bool     Trade_GBPJPY = true;
input bool     Trade_GBPNZD = true;
input bool     Trade_USDCAD = true;
input bool     Trade_USDJPY = true;

//--- Metals
input group "=== METALS ==="
input bool     Trade_XAGUSD = true;             // Silver
input bool     Trade_XAUUSD = true;             // Gold

//--- Crypto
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

//--- Indices
input group "=== INDICES ==="
input bool     Trade_AUS200 = true;             // Australia 200
input bool     Trade_GER30  = true;             // Germany 30
input bool     Trade_HKIND  = true;             // Hong Kong Index
input bool     Trade_UK100  = true;             // UK 100
input bool     Trade_US100  = true;             // NASDAQ 100

//--- Backtesting
input group "=== BACKTESTING ==="
input int      BacktestCandleLimit = 400;       // Candle limit (reduces PC load)

//--- System Settings
input group "=== SYSTEM SETTINGS ==="
input int      MagicNumber = 123456789;         // Magic Number

//+------------------------------------------------------------------+
//| GLOBAL VARIABLES                                                 |
//+------------------------------------------------------------------+
int  g_MagicNumber   = 0;
bool trailingEnabled = false;

CTrade         m_trade;
CPositionInfo  m_position;
CAccountInfo   m_account;

// Symbol structure
struct OneChartSymbol
{
    string   name;
    string   brokerSymbol;
    bool     enabled;
    bool     available;
    bool     tradingPaused;
    datetime pauseUntil;

    int      lowerTF_ema;
    int      higherTF_ema;

    int      consecutiveLosses;
    int      totalTrades;
    int      winningTrades;
    double   totalProfit;
    double   winRate;

    bool     hasPosition;
    ulong    positionTicket;
    datetime lastTradeTime;
    double   entryPrice;
    double   currentSL;
    double   currentTP;
    double   positionLotSize;

    // Trailing Stop tracking
    bool     trailingActive;
    double   maxProfitSeen;

    datetime lastBullishCross;
    datetime lastBearishCross;
    int      symbolType;
};

OneChartSymbol symbols[100];
int activeSymbols = 0;

// Performance
double   dailyStartBalance          = 0.0;
double   currentDailyProfit         = 0.0;
double   currentDailyLoss           = 0.0;
double   totalFloatingPnL           = 0.0;
bool     dailyTargetReached         = false;
bool     dailyLossLimitReached      = false;
bool     emergencyStopActive        = false;
bool     floatingProfitLimitReached = false;
int      totalOpenPositions         = 0;
datetime lastTradeTime              = 0;
datetime lastDailyReset             = 0;

// Parsed reset time
int g_resetHour   = 3;
int g_resetMinute = 0;

// Panel
string panelName    = "OneChartPanel";
bool   panelCreated = false;
double overallWinRate  = 0.0;
int    totalTradesAll  = 0;
int    totalWinsAll    = 0;
double totalProfitAll  = 0.0;
ulong  lastPanelTsUs   = 0;

// Auto-panel dimensions — BIGGER
int g_panelX      = 6;
int g_panelY      = 18;
int g_panelW      = 580;
int g_panelH      = 800;
int g_fontSize    = 11;
int g_lineHeight  = 20;

// Weekly performance
struct DayPerf
{
    string day;
    int    trades;
    int    wins;
    double pnl;
};
DayPerf week[7];

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
    // Initialize weekly array
    string dayNames[7] = {"Monday","Tuesday","Wednesday","Thursday","Friday","Saturday","Sunday"};
    for(int d = 0; d < 7; d++)
    {
        week[d].day    = dayNames[d];
        week[d].trades = 0;
        week[d].wins   = 0;
        week[d].pnl    = 0.0;
    }

    // Magic number
    if(MagicNumber == 0)
    {
        long accNum = AccountInfoInteger(ACCOUNT_LOGIN);
        g_MagicNumber = (int)(accNum % 999999);
        if(g_MagicNumber == 0) g_MagicNumber = 627627;
    }
    else
        g_MagicNumber = MagicNumber;

    // Trailing enabled?
    trailingEnabled = (TrailingStopActivation > 0);

    // Parse StartTradingTime for daily reset
    string resetParts[];
    if(StringSplit(StartTradingTime, ':', resetParts) >= 2)
    {
        g_resetHour   = (int)StringToInteger(resetParts[0]);
        g_resetMinute = (int)StringToInteger(resetParts[1]);
    }

    // Balance
    dailyStartBalance = m_account.Balance();
    lastDailyReset    = TimeCurrent();

    // Symbols
    InitializeOneChartSymbols();
    if(activeSymbols == 0)
    {
        Print("❌ No symbols available on this broker!");
        return INIT_FAILED;
    }

    // Indicators
    if(!InitializeIndicators())
    {
        Print("❌ Failed to initialize indicators");
        return INIT_FAILED;
    }

    // Trade object
    m_trade.SetExpertMagicNumber(g_MagicNumber);
    m_trade.SetMarginMode();
    m_trade.SetTypeFillingBySymbol(_Symbol);

    // Weekly history
    LoadWeeklyPerformance();

    // Backtesting
    if(MQLInfoInteger(MQL_TESTER))
        SetupBacktesting();

    // Panel
    if(ShowPerformancePanel && (!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE)))
        CreatePerformancePanel();

    // Print configuration
    Print("═══════════════════════════════════════════════");
    Print("🎯 FUNDED ACCOUNT BOT V33.2 — TRAILING STOP");
    Print("📊 Account: ", AccountInfoInteger(ACCOUNT_LOGIN), " | Magic: ", g_MagicNumber);
    Print("📊 Managing ", activeSymbols, " symbols");
    Print("⚙️ EMA(", FastEMA_Period, "/", HTF_EMA_Period, ") on ",
          EnumToString((ENUM_TIMEFRAMES)LowerTF), "/", EnumToString((ENUM_TIMEFRAMES)HigherTF));
    Print("💰 Lot: ", FixedLot,
          " | TP: $", TakeProfitDollar, (TakeProfitDollar == 0 ? " (OFF)" : ""),
          " | SL: $", StopLossDollar, (StopLossDollar == 0 ? " (OFF)" : ""));

    if(trailingEnabled)
    {
        Print("🚀 TRAILING: Activate=$", TrailingStopActivation,
              " | BE=$", BreakevenSLAmount,
              " | Step=$", TrailingStopStep);
        if(BreakevenSLAmount > TrailingStopActivation)
            Print("⚠️ WARNING: BreakevenSL($", BreakevenSLAmount,
                  ") > Activation($", TrailingStopActivation, ")");
    }
    else
        Print("⚠️ TRAILING STOP: DISABLED (TrailingStopActivation=0)");

    Print("🕐 Hours: ", StartTradingTime, " - ", StopTradingTime,
          " | Daily Reset: ", StartTradingTime);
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

    int totalBars = iBars(_Symbol, (ENUM_TIMEFRAMES)LowerTF);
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
    symbols[idx].name              = baseName;
    symbols[idx].brokerSymbol      = brokerSymbol;
    symbols[idx].enabled           = true;
    symbols[idx].available         = true;
    symbols[idx].tradingPaused     = false;
    symbols[idx].pauseUntil        = 0;
    symbols[idx].lowerTF_ema       = INVALID_HANDLE;
    symbols[idx].higherTF_ema      = INVALID_HANDLE;
    symbols[idx].consecutiveLosses = 0;
    symbols[idx].totalTrades       = 0;
    symbols[idx].winningTrades     = 0;
    symbols[idx].totalProfit       = 0.0;
    symbols[idx].winRate           = 0.0;
    symbols[idx].hasPosition       = false;
    symbols[idx].positionTicket    = 0;
    symbols[idx].lastTradeTime     = 0;
    symbols[idx].entryPrice        = 0.0;
    symbols[idx].currentSL         = 0.0;
    symbols[idx].currentTP         = 0.0;
    symbols[idx].positionLotSize   = 0.0;
    symbols[idx].trailingActive    = false;
    symbols[idx].maxProfitSeen     = 0.0;
    symbols[idx].lastBullishCross  = 0;
    symbols[idx].lastBearishCross  = 0;
    symbols[idx].symbolType        = symbolType;

    Print("✅ Added: ", baseName, " → ", brokerSymbol);
    activeSymbols++;
}

//+------------------------------------------------------------------+
//| Find broker symbol (universal prefix match)                      |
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
//| Initialize indicators                                            |
//+------------------------------------------------------------------+
bool InitializeIndicators()
{
    for(int i = 0; i < activeSymbols; i++)
    {
        string sym = symbols[i].brokerSymbol;
        symbols[i].lowerTF_ema  = iMA(sym, (ENUM_TIMEFRAMES)LowerTF, FastEMA_Period, 0, MODE_EMA, PRICE_CLOSE);
        symbols[i].higherTF_ema = iMA(sym, (ENUM_TIMEFRAMES)HigherTF, HTF_EMA_Period, 0, MODE_EMA, PRICE_CLOSE);

        if(symbols[i].lowerTF_ema == INVALID_HANDLE || symbols[i].higherTF_ema == INVALID_HANDLE)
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
//| BIGGER PANEL: Recalculate panel dimensions                       |
//+------------------------------------------------------------------+
void RecalcPanelDimensions()
{
    int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
    int chartH = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
    if(chartW < 100) chartW = 1200;
    if(chartH < 100) chartH = 800;

    g_panelW = MathMax(480, MathMin(780, (int)(chartW * 0.52)));
    g_panelX = 6;
    g_panelY = 18;

    if(chartH >= 1200)      { g_fontSize = 13; g_lineHeight = 24; }
    else if(chartH >= 900)  { g_fontSize = 12; g_lineHeight = 22; }
    else if(chartH >= 700)  { g_fontSize = 11; g_lineHeight = 20; }
    else if(chartH >= 500)  { g_fontSize = 10; g_lineHeight = 18; }
    else                    { g_fontSize = 9;  g_lineHeight = 16; }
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
        ObjectSetInteger(0, panelName, OBJPROP_YSIZE, 500);
        ObjectSetInteger(0, panelName, OBJPROP_BGCOLOR, C'10,10,18');
        ObjectSetInteger(0, panelName, OBJPROP_BORDER_COLOR, C'70,70,85');
        ObjectSetInteger(0, panelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
        ObjectSetInteger(0, panelName, OBJPROP_STYLE, STYLE_SOLID);
        ObjectSetInteger(0, panelName, OBJPROP_WIDTH, 2);
        ObjectSetInteger(0, panelName, OBJPROP_BACK, false);
        ObjectSetInteger(0, panelName, OBJPROP_SELECTABLE, false);
        ObjectSetInteger(0, panelName, OBJPROP_HIDDEN, true);
        panelCreated = true;
    }
}

//+------------------------------------------------------------------+
//| Create panel text — ALL BOLD, ALL WHITE                          |
//+------------------------------------------------------------------+
void CreatePanelText(string text, int lineNumber, int fontSize, bool isHeader)
{
    string obj = panelName + "_t_" + IntegerToString(lineNumber);
    ObjectDelete(0, obj);
    if(ObjectCreate(0, obj, OBJ_LABEL, 0, 0, 0))
    {
        ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, g_panelX + 12);
        ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, g_panelY + 12 + lineNumber * g_lineHeight);
        ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
        ObjectSetInteger(0, obj, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
        ObjectSetString(0, obj, OBJPROP_TEXT, text);
        ObjectSetString(0, obj, OBJPROP_FONT, "Arial Bold");

        if(isHeader)
        {
            ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, fontSize + 1);
            ObjectSetInteger(0, obj, OBJPROP_COLOR, clrWhite);
        }
        else
        {
            ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, fontSize);
            ObjectSetInteger(0, obj, OBJPROP_COLOR, C'235,235,245');
        }

        ObjectSetInteger(0, obj, OBJPROP_BACK, false);
        ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
        ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
    }
}

//+------------------------------------------------------------------+
//| Colored text variant for P&L values                              |
//+------------------------------------------------------------------+
void CreatePanelTextColored(string text, int lineNumber, int fontSize, color textColor)
{
    string obj = panelName + "_t_" + IntegerToString(lineNumber);
    ObjectDelete(0, obj);
    if(ObjectCreate(0, obj, OBJ_LABEL, 0, 0, 0))
    {
        ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, g_panelX + 12);
        ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, g_panelY + 12 + lineNumber * g_lineHeight);
        ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
        ObjectSetInteger(0, obj, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
        ObjectSetString(0, obj, OBJPROP_TEXT, text);
        ObjectSetString(0, obj, OBJPROP_FONT, "Arial Bold");
        ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, fontSize);
        ObjectSetInteger(0, obj, OBJPROP_COLOR, textColor);
        ObjectSetInteger(0, obj, OBJPROP_BACK, false);
        ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
        ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
    }
}

//+------------------------------------------------------------------+
//| Weekly column cell — aligned under headers                       |
//+------------------------------------------------------------------+
void CreateWeeklyCell(string text, int lineNum, int col, int fontSize, color textColor, bool isHeader)
{
    int colX[4];
    colX[0] = g_panelX + 15;
    colX[1] = g_panelX + 120;
    colX[2] = g_panelX + 240;
    colX[3] = g_panelX + 360;

    string obj = panelName + "_w_" + IntegerToString(lineNum) + "_" + IntegerToString(col);
    ObjectDelete(0, obj);
    if(ObjectCreate(0, obj, OBJ_LABEL, 0, 0, 0))
    {
        ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, colX[col]);
        ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, g_panelY + 12 + lineNum * g_lineHeight);
        ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
        ObjectSetInteger(0, obj, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
        ObjectSetString(0, obj, OBJPROP_TEXT, text);
        ObjectSetString(0, obj, OBJPROP_FONT, "Arial Bold");
        ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, isHeader ? fontSize + 1 : fontSize);
        ObjectSetInteger(0, obj, OBJPROP_COLOR, textColor);
        ObjectSetInteger(0, obj, OBJPROP_BACK, false);
        ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
        ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
    }
}

//+------------------------------------------------------------------+
//| Clean all panel objects                                          |
//+------------------------------------------------------------------+
void CleanPanelObjects()
{
    for(int i = 0; i < 200; i++)
        ObjectDelete(0, panelName + "_t_" + IntegerToString(i));
    for(int r = 0; r < 50; r++)
        for(int c = 0; c < 4; c++)
            ObjectDelete(0, panelName + "_w_" + IntegerToString(r) + "_" + IntegerToString(c));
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
//| Full panel update — BIGGER, ALL BOLD, ALL WHITE                  |
//+------------------------------------------------------------------+
void UpdatePerformancePanel()
{
    if(!ShowPerformancePanel || !panelCreated) return;

    // Clean all old objects
    CleanPanelObjects();

    // Recalculate dimensions
    RecalcPanelDimensions();
    ObjectSetInteger(0, panelName, OBJPROP_XDISTANCE, g_panelX);
    ObjectSetInteger(0, panelName, OBJPROP_YDISTANCE, g_panelY);
    ObjectSetInteger(0, panelName, OBJPROP_XSIZE, g_panelW);

    // P&L calculation
    double totalPnL = currentDailyProfit - currentDailyLoss;
    if(IncludeFloatingPnL) totalPnL += totalFloatingPnL;

    int ln = 0;
    int fs = g_fontSize;

    // ══════════════ HEADER SECTION ══════════════
    CreatePanelText("🎯  FUNDED BOT V33 — TRAILING STOP", ln++, fs + 2, true);
    CreatePanelText("Account: " + IntegerToString((int)AccountInfoInteger(ACCOUNT_LOGIN)) +
                    "   Magic: " + IntegerToString(g_MagicNumber), ln++, fs, false);
    CreatePanelText("TF: " + EnumToString((ENUM_TIMEFRAMES)LowerTF) +
                    "  |  EMA(" + IntegerToString(FastEMA_Period) + "/" + IntegerToString(HTF_EMA_Period) + ")", ln++, fs, false);

    // TP / SL / Lot
    string tpS = TakeProfitDollar > 0 ? "$" + DoubleToString(TakeProfitDollar, 1) : "OFF";
    string slS = StopLossDollar > 0   ? "$" + DoubleToString(StopLossDollar, 1)   : "OFF";
    CreatePanelText("TP: " + tpS + "  |  SL: " + slS + "  |  Lot: " + DoubleToString(FixedLot, 2), ln++, fs, true);

    // Trailing info
    if(trailingEnabled)
        CreatePanelText("🚀 TRAIL: Act $" + DoubleToString(TrailingStopActivation, 1) +
                        "  |  BE $" + DoubleToString(BreakevenSLAmount, 1) +
                        "  |  Step $" + DoubleToString(TrailingStopStep, 1), ln++, fs, true);
    else
        CreatePanelText("❌  TRAILING: DISABLED", ln++, fs, true);

    CreatePanelText("Hours: " + StartTradingTime + " – " + StopTradingTime +
                    "  |  Reset: " + StartTradingTime, ln++, fs, false);
    CreatePanelText("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━", ln++, fs - 2, false);

    // ══════════════ P&L & STATUS ══════════════
    color pnlColor = (totalPnL >= 0) ? clrLime : clrRed;
    CreatePanelTextColored("Daily P&L: $" + DoubleToString(totalPnL, 2) +
                           "    Float: $" + DoubleToString(totalFloatingPnL, 2), ln++, fs + 1, pnlColor);

    CreatePanelText("Positions: " + IntegerToString(totalOpenPositions) + "/" + IntegerToString(MaxOpenPositions) +
                    "  |  WR: " + DoubleToString(overallWinRate, 1) +
                    "%  |  Trades: " + IntegerToString(totalTradesAll), ln++, fs + 1, true);

    // Groups
    CreatePanelText("FX(" + (EnableForexPairs ? "ON" : "OFF") +
                    ")  Metal(" + (EnableMetals ? "ON" : "OFF") +
                    ")  Crypto(" + (EnableCrypto ? "ON" : "OFF") +
                    ")  Index(" + (EnableIndices ? "ON" : "OFF") + ")", ln++, fs, false);

    // Status
    string status = "ACTIVE";
    if(dailyTargetReached)         status = "🎯  TARGET REACHED";
    else if(dailyLossLimitReached) status = "🛑  LOSS LIMIT — WAIT RESET";
    else if(emergencyStopActive)   status = "🚨  EMERGENCY STOP";
    else if(trailingEnabled)       status += " — TRAILING";
    CreatePanelText("Status: " + status, ln++, fs + 1, true);
    CreatePanelText("Time: " + TimeToString(TimeCurrent(), TIME_MINUTES), ln++, fs, false);

    // Active & trailing counts
    int actCnt = 0, trailCnt = 0;
    for(int i = 0; i < activeSymbols; i++)
    {
        if(!symbols[i].tradingPaused) actCnt++;
        if(symbols[i].hasPosition && symbols[i].trailingActive) trailCnt++;
    }
    CreatePanelText("Active: " + IntegerToString(actCnt) + "/" + IntegerToString(activeSymbols) +
                    "  |  Trailing: " + IntegerToString(trailCnt), ln++, fs, true);
    CreatePanelText("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━", ln++, fs - 2, false);

    // ══════════════ SYMBOLS LIST ══════════════
    CreatePanelText("SYMBOLS:", ln++, fs + 1, true);
    for(int i = 0; i < activeSymbols; i++)
    {
        string st = symbols[i].tradingPaused ? "⏸" : "✅";
        string tr = "";
        if(symbols[i].hasPosition && symbols[i].trailingActive)
            tr = " [TRAIL]";

        color symColor = clrWhite;
        if(symbols[i].totalProfit > 0) symColor = clrLime;
        else if(symbols[i].totalProfit < 0) symColor = clrOrangeRed;

        CreatePanelTextColored(st + "  " + symbols[i].name + tr +
                               "  |  P/L: " + DoubleToString(symbols[i].totalProfit, 2) +
                               "  |  WR: " + DoubleToString(symbols[i].winRate, 1) + "%",
                               ln++, fs, symColor);
    }

    // Total P/L
    color totalColor = (totalProfitAll >= 0) ? clrLime : clrRed;
    CreatePanelTextColored("Total P/L: $" + DoubleToString(totalProfitAll, 2), ln++, fs + 1, totalColor);
    CreatePanelText("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━", ln++, fs - 2, false);

    // ══════════════ WEEKLY REPORT — ALIGNED COLUMNS ══════════════
    CreatePanelText("WEEKLY:", ln++, fs + 1, true);

    // Column headers
    CreateWeeklyCell("Day",    ln, 0, fs, clrWhite, true);
    CreateWeeklyCell("Trades", ln, 1, fs, clrWhite, true);
    CreateWeeklyCell("WR",     ln, 2, fs, clrWhite, true);
    CreateWeeklyCell("PnL",    ln, 3, fs, clrWhite, true);
    ln++;

    // Data rows — values aligned under headers
    for(int d = 0; d < 7; d++)
    {
        double wr = (week[d].trades > 0) ? (double)week[d].wins / week[d].trades * 100.0 : 0.0;
        color dayColor = clrWhite;
        if(week[d].pnl > 0) dayColor = clrLime;
        else if(week[d].pnl < 0) dayColor = clrOrangeRed;

        CreateWeeklyCell(StringSubstr(week[d].day, 0, 3), ln, 0, fs, dayColor, false);
        CreateWeeklyCell(IntegerToString(week[d].trades),  ln, 1, fs, dayColor, false);
        CreateWeeklyCell(DoubleToString(wr, 1) + "%",      ln, 2, fs, dayColor, false);
        CreateWeeklyCell(DoubleToString(week[d].pnl, 2),   ln, 3, fs, dayColor, false);
        ln++;
    }

    // ══════════════ AUTO-SIZE PANEL HEIGHT ══════════════
    int chartH = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
    if(chartH < 100) chartH = 800;
    int panelH = MathMin((ln + 1) * g_lineHeight + 35, chartH - 30);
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

    if(CheckDailyLimits()) { TryUpdatePanelThrottled(); return; }
    if(emergencyStopActive) { TryUpdatePanelThrottled(); return; }
    if(CheckFloatingLimits()) { TryUpdatePanelThrottled(); return; }
    if(CheckMarginSafety()) { TryUpdatePanelThrottled(); return; }

    if(trailingEnabled) ManageTrailingStops();

    if(totalOpenPositions >= MaxOpenPositions) { TryUpdatePanelThrottled(); return; }
    if(!CanPlaceQualityTrade()) { TryUpdatePanelThrottled(); return; }

    ProcessSymbolsSequentially();

    TryUpdatePanelThrottled();
}

//+------------------------------------------------------------------+
//| Trailing Stop Management — Continuous Step Trail                 |
//|                                                                  |
//| 1. When profit >= TrailingStopActivation → activate, lock BE     |
//| 2. After activation, SL trails: maxProfit - TrailingStopStep     |
//| 3. SL only moves in favorable direction (never backwards)        |
//+------------------------------------------------------------------+
void ManageTrailingStops()
{
    for(int i = 0; i < activeSymbols; i++)
    {
        if(!symbols[i].hasPosition) continue;

        if(!PositionSelectByTicket(symbols[i].positionTicket))
        {
            symbols[i].hasPosition   = false;
            symbols[i].trailingActive = false;
            symbols[i].maxProfitSeen  = 0.0;
            continue;
        }

        double currentProfit = PositionGetDouble(POSITION_PROFIT);
        double currentSL     = PositionGetDouble(POSITION_SL);
        double actualLot     = PositionGetDouble(POSITION_VOLUME);
        bool   isBuy         = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
        string sym           = symbols[i].brokerSymbol;

        // ── STEP 1: ACTIVATION — lock breakeven profit ──
        if(!symbols[i].trailingActive && currentProfit >= TrailingStopActivation)
        {
            double newSL = CalculatePriceFromDollarRisk(sym, symbols[i].entryPrice,
                           BreakevenSLAmount, actualLot, isBuy);
            if(IsValidTrailingUpdate(isBuy, newSL, currentSL))
            {
                if(m_trade.PositionModify(symbols[i].positionTicket, newSL, symbols[i].currentTP))
                {
                    symbols[i].currentSL      = newSL;
                    symbols[i].trailingActive  = true;
                    symbols[i].maxProfitSeen   = currentProfit;
                    Print("🚀 TRAIL ACTIVATED: ", symbols[i].name,
                          " | Locked $", DoubleToString(BreakevenSLAmount, 1),
                          " | Profit: $", NormalizeDouble(currentProfit, 2),
                          " | SL→", newSL);
                }
            }
        }

        // ── STEP 2: CONTINUOUS TRAILING — step by step ──
        if(symbols[i].trailingActive && TrailingStopStep > 0)
        {
            // Track peak profit
            if(currentProfit > symbols[i].maxProfitSeen)
                symbols[i].maxProfitSeen = currentProfit;

            // Desired lock = peak profit minus trailing distance
            double desiredLock = symbols[i].maxProfitSeen - TrailingStopStep;

            // Only trail if better than breakeven lock
            if(desiredLock > BreakevenSLAmount)
            {
                double newSL = CalculatePriceFromDollarRisk(sym, symbols[i].entryPrice,
                               desiredLock, actualLot, isBuy);
                if(IsValidTrailingUpdate(isBuy, newSL, currentSL))
                {
                    if(m_trade.PositionModify(symbols[i].positionTicket, newSL, symbols[i].currentTP))
                    {
                        symbols[i].currentSL = newSL;
                        Print("📈 TRAIL UPDATE: ", symbols[i].name,
                              " | Lock $", NormalizeDouble(desiredLock, 2),
                              " | Peak: $", NormalizeDouble(symbols[i].maxProfitSeen, 2),
                              " | SL→", newSL);
                    }
                }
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

    for(int i = 0; i < activeSymbols; i++)
    {
        if(symbols[i].hasPosition && !PositionSelectByTicket(symbols[i].positionTicket))
        {
            symbols[i].hasPosition    = false;
            symbols[i].trailingActive = false;
            symbols[i].maxProfitSeen  = 0.0;
        }
    }

    UpdateOverallPerformance();
}

//+------------------------------------------------------------------+
//| Update overall performance                                       |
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
//| Check daily limits (0=DISABLE)                                   |
//+------------------------------------------------------------------+
bool CheckDailyLimits()
{
    double totalPnL = currentDailyProfit - currentDailyLoss;
    if(IncludeFloatingPnL) totalPnL += totalFloatingPnL;

    if(DailyProfitTarget > 0 && totalPnL >= DailyProfitTarget && !dailyTargetReached)
    {
        dailyTargetReached = true;
        CloseAllPositions("DAILY TARGET $" + IntegerToString(DailyProfitTarget));
        Print("🎯 DAILY TARGET REACHED! P&L: $", NormalizeDouble(totalPnL, 2));
        return true;
    }

    if(DailyLossLimit > 0 && totalPnL <= -(double)DailyLossLimit && !dailyLossLimitReached)
    {
        dailyLossLimitReached = true;
        CloseAllPositions("DAILY LOSS LIMIT $" + IntegerToString(DailyLossLimit));
        Print("🛑 DAILY LOSS LIMIT! P&L: $", NormalizeDouble(totalPnL, 2),
              " — Wait reset at ", StartTradingTime);
        return true;
    }

    return ((DailyProfitTarget > 0 && dailyTargetReached) ||
            (DailyLossLimit > 0 && dailyLossLimitReached));
}

//+------------------------------------------------------------------+
//| Check floating limits (0=DISABLE)                                |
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
//| Post-trade margin safety (0=DISABLE)                             |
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
            CloseAllPositions("MARGIN " + DoubleToString(marginPct, 1) + "%");
            Print("🚨 MARGIN LIMIT: ", NormalizeDouble(marginPct, 1), "%");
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
        Print("⚠️ Margin rejected: ", symbol, " | ", NormalizeDouble(afterPct, 1), "% > ", MaxMarginUsage, "%");
        return false;
    }
    return true;
}

//+------------------------------------------------------------------+
//| Anti-HFT quality check                                           |
//+------------------------------------------------------------------+
bool CanPlaceQualityTrade()
{
    return (TimeCurrent() - lastTradeTime >= MinutesDelayBetweenTrades * 60);
}

//+------------------------------------------------------------------+
//| Process symbols sequentially                                     |
//+------------------------------------------------------------------+
void ProcessSymbolsSequentially()
{
    static int currentIdx = 0;
    static datetime lastProcess = 0;

    if(TimeCurrent() - lastProcess < 15) return;

    if(currentIdx >= activeSymbols) currentIdx = 0;

    if(symbols[currentIdx].enabled && symbols[currentIdx].available)
        ProcessSymbol(currentIdx);

    currentIdx++;
    lastProcess = TimeCurrent();
}

//+------------------------------------------------------------------+
//| Process single symbol for entry signals                          |
//+------------------------------------------------------------------+
void ProcessSymbol(int idx)
{
    if(IsSymbolPaused(idx)) return;
    if(TimeCurrent() - symbols[idx].lastTradeTime < MinutesDelayBetweenTrades * 60 * 2) return;

    string sym = symbols[idx].brokerSymbol;

    double lowerEMA[], higherEMA[];
    if(CopyBuffer(symbols[idx].lowerTF_ema, 0, 0, 4, lowerEMA) <= 0) return;
    if(CopyBuffer(symbols[idx].higherTF_ema, 0, 0, 4, higherEMA) <= 0) return;
    ArraySetAsSeries(lowerEMA, true);
    ArraySetAsSeries(higherEMA, true);

    double curClose  = iClose(sym, (ENUM_TIMEFRAMES)LowerTF, 1);
    double prevClose = iClose(sym, (ENUM_TIMEFRAMES)LowerTF, 2);
    double htfClose  = iClose(sym, (ENUM_TIMEFRAMES)HigherTF, 1);
    if(curClose <= 0 || prevClose <= 0 || htfClose <= 0) return;

    int htfTrend = 0;
    if(htfClose > higherEMA[1])      htfTrend = 1;
    else if(htfClose < higherEMA[1]) htfTrend = -1;

    bool bullishCross = false, bearishCross = false;
    datetime barTime = iTime(sym, (ENUM_TIMEFRAMES)LowerTF, 1);

    if(curClose > lowerEMA[1] && prevClose <= lowerEMA[2])
    {
        if(symbols[idx].lastBullishCross != barTime)
        {
            symbols[idx].lastBullishCross = barTime;
            bullishCross = true;
        }
    }
    if(curClose < lowerEMA[1] && prevClose >= lowerEMA[2])
    {
        if(symbols[idx].lastBearishCross != barTime)
        {
            symbols[idx].lastBearishCross = barTime;
            bearishCross = true;
        }
    }

    // === BULLISH CROSS ===
    if(bullishCross)
    {
        Print("🟢 ", sym, " — Price > EMA(", FastEMA_Period, ") | HTF: ",
              (htfTrend > 0 ? "BULL✅" : htfTrend < 0 ? "BEAR❌" : "NEUT➡️"));

        if(RequireHTFAlignment && htfTrend <= 0)
        {
            Print("⚠️ ", sym, " — BUY skipped: HTF not bullish");
            return;
        }

        if(symbols[idx].hasPosition && CloseOppositeTrades)
        {
            if(PositionSelectByTicket(symbols[idx].positionTicket) &&
               PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_SELL)
            {
                m_trade.PositionClose(symbols[idx].positionTicket);
                Print("🔄 Closed opposite SELL: ", sym);
                symbols[idx].hasPosition    = false;
                symbols[idx].trailingActive = false;
                symbols[idx].maxProfitSeen  = 0.0;
            }
        }

        if(!symbols[idx].hasPosition)
            ExecuteTrade(idx, 1, htfTrend);
    }

    // === BEARISH CROSS ===
    if(bearishCross)
    {
        Print("🔴 ", sym, " — Price < EMA(", FastEMA_Period, ") | HTF: ",
              (htfTrend > 0 ? "BULL❌" : htfTrend < 0 ? "BEAR✅" : "NEUT➡️"));

        if(RequireHTFAlignment && htfTrend >= 0)
        {
            Print("⚠️ ", sym, " — SELL skipped: HTF not bearish");
            return;
        }

        if(symbols[idx].hasPosition && CloseOppositeTrades)
        {
            if(PositionSelectByTicket(symbols[idx].positionTicket) &&
               PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
            {
                m_trade.PositionClose(symbols[idx].positionTicket);
                Print("🔄 Closed opposite BUY: ", sym);
                symbols[idx].hasPosition    = false;
                symbols[idx].trailingActive = false;
                symbols[idx].maxProfitSeen  = 0.0;
            }
        }

        if(!symbols[idx].hasPosition)
            ExecuteTrade(idx, -1, htfTrend);
    }
}

//+------------------------------------------------------------------+
//| Execute trade                                                    |
//+------------------------------------------------------------------+
void ExecuteTrade(int idx, int signal, int htfTrend)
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

    if(!CheckPreTradeMargin(sym, lotSize)) return;

    bool isBuy = (signal > 0);
    double entryPrice = isBuy ? ask : bid;

    double slPrice = 0, tpPrice = 0;

    if(StopLossDollar > 0)
        slPrice = CalculatePriceFromDollarRisk(sym, entryPrice, -StopLossDollar, lotSize, isBuy);
    if(TakeProfitDollar > 0)
        tpPrice = CalculatePriceFromDollarRisk(sym, entryPrice, TakeProfitDollar, lotSize, isBuy);

    string comment = (isBuy ? "BUY" : "SELL") + "-V33";
    if(TakeProfitDollar > 0) comment += " TP:$" + DoubleToString(TakeProfitDollar, 1);
    if(StopLossDollar > 0)   comment += " SL:$" + DoubleToString(StopLossDollar, 1);
    if(trailingEnabled)      comment += " TR:$" + DoubleToString(TrailingStopActivation, 1);

    bool success = false;
    if(isBuy)
        success = m_trade.Buy(lotSize, sym, ask, slPrice, tpPrice, comment);
    else
        success = m_trade.Sell(lotSize, sym, bid, slPrice, tpPrice, comment);

    if(success)
    {
        symbols[idx].hasPosition     = true;
        symbols[idx].positionTicket  = m_trade.ResultOrder();
        symbols[idx].entryPrice      = entryPrice;
        symbols[idx].currentSL       = slPrice;
        symbols[idx].currentTP       = tpPrice;
        symbols[idx].lastTradeTime   = TimeCurrent();
        symbols[idx].totalTrades++;
        symbols[idx].positionLotSize = lotSize;
        symbols[idx].trailingActive  = false;
        symbols[idx].maxProfitSeen   = 0.0;

        lastTradeTime = TimeCurrent();

        string tpInfo = TakeProfitDollar > 0 ? "$" + DoubleToString(TakeProfitDollar, 1) : "OFF";
        string slInfo = StopLossDollar > 0   ? "$" + DoubleToString(StopLossDollar, 1)   : "OFF";
        string trInfo = trailingEnabled ? " | TRAIL:$" + DoubleToString(TrailingStopActivation, 1) : "";

        Print("✅ ", (isBuy ? "BUY" : "SELL"), ": ", sym,
              " @ ", NormalizeDouble(entryPrice, 5),
              " | TP:", tpInfo, " | SL:", slInfo, trInfo);
    }
    else
    {
        Print("❌ Trade failed: ", sym, " | Error: ", GetLastError());
    }
}

//+------------------------------------------------------------------+
//| Calculate price from dollar risk                                 |
//+------------------------------------------------------------------+
double CalculatePriceFromDollarRisk(string symbol, double entryPrice, double dollarAmount,
                                     double lotSize, bool forBuy)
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
        symbols[i].hasPosition    = false;
        symbols[i].trailingActive = false;
        symbols[i].maxProfitSeen  = 0.0;
    }
    Print("🛑 All positions closed: ", reason);
}

//+------------------------------------------------------------------+
//| Daily reset at StartTradingTime                                  |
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
              " — Balance: $", NormalizeDouble(dailyStartBalance, 2));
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
//| Trade transaction tracking                                       |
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

        string exitType = "NORMAL";
        if(symbols[sIdx].trailingActive && profit > 0)
            exitType = "TRAIL";

        if(profit > 0)
        {
            symbols[sIdx].winningTrades++;
            symbols[sIdx].consecutiveLosses = 0;
            Print("✅ WIN (", exitType, "): ", symbols[sIdx].name, " +$", NormalizeDouble(profit, 2));
        }
        else if(profit < 0)
        {
            symbols[sIdx].consecutiveLosses++;
            Print("📉 LOSS: ", symbols[sIdx].name, " -$", NormalizeDouble(MathAbs(profit), 2));

            if(EnableSymbolPause && symbols[sIdx].consecutiveLosses >= MaxConsecutiveLosses)
            {
                symbols[sIdx].tradingPaused = true;
                symbols[sIdx].pauseUntil    = TimeCurrent() + SymbolPauseHours * 3600;
                Print("⏸️ PAUSED: ", symbols[sIdx].name, " for ", SymbolPauseHours, "h");
            }
        }

        if(symbols[sIdx].totalTrades > 0)
            symbols[sIdx].winRate = (double)symbols[sIdx].winningTrades / symbols[sIdx].totalTrades * 100.0;

        symbols[sIdx].hasPosition    = false;
        symbols[sIdx].trailingActive = false;
        symbols[sIdx].maxProfitSeen  = 0.0;
    }

    // Update weekly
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
        if(symbols[i].lowerTF_ema  != INVALID_HANDLE) IndicatorRelease(symbols[i].lowerTF_ema);
        if(symbols[i].higherTF_ema != INVALID_HANDLE) IndicatorRelease(symbols[i].higherTF_ema);
    }

    ChartRedraw();

    double totalPnL = currentDailyProfit - currentDailyLoss;
    if(IncludeFloatingPnL) totalPnL += totalFloatingPnL;

    Print("═══════════════════════════════════════════════");
    Print("🎯 Bot V33.2 deactivated — TRAILING STOP");
    Print("💰 Final P&L: $", NormalizeDouble(totalPnL, 2));
    Print("🏆 Win rate: ", NormalizeDouble(overallWinRate, 1), "% (", totalTradesAll, " trades)");
    if(trailingEnabled)
        Print("🚀 Trail: Act=$", TrailingStopActivation,
              " | BE=$", BreakevenSLAmount,
              " | Step=$", TrailingStopStep);
    Print("═══════════════════════════════════════════════");
}
//+------------------------------------------------------------------+