//+------------------------------------------------------------------+
//|            TradingBot627_OneChart_AutoPanel_Updated.mq5          |
//|                    Simplified Trend Following Strategy           |
//|        Single EMA + HTF Filter + Professional Dashboard         |
//+------------------------------------------------------------------+
#property copyright "TradingBot627 - Updated Trend Edition"
#property link      "TradingBot627.pro"
#property version   "33.0" // ENHANCED: Universal Symbol Auto-Detection
#property description "Simplified Trend Following: Fast EMA + HTF EMA + SIMPLE TRAILING STOP"
#property description "UNIVERSAL SYMBOL DETECTION: Auto-detects ALL symbol variations (.FIX, .V, .AZ, etc.)"
#property description "Compatible with MT5 Strategy Tester: Use TestCurrentSymbolOnly for single-symbol backtests"
#property description "SIMPLE TRAILING: Set TrailingStop=0 to disable, >0 to enable at that profit level"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\AccountInfo.mqh>
#include <Trade\OrderInfo.mqh>
#include <Trade\HistoryOrderInfo.mqh>
#include <Trade\DealInfo.mqh>
#include <Object.mqh>
#include <StdLibErr.mqh>

//--- Daily Reset Settings (Customizable group for daily operations)
input group "=== DAILY RESET & TRADING HOURS ==="
input int      DailyResetHour = 2;           // Daily reset hour (0-23)
input bool     AutoStopOnTarget = true;      // Stop trading when target reached
input bool     AutoStopOnLoss = true;        // Stop trading when loss limit hit
input bool     IncludeFloatingPnL = true;    // Include floating P&L in calculations
input string   StartTradingTime = "03:00";   // Start trading time (HH:MM)
input string   StopTradingTime = "23:30";    // Stop trading time (HH:MM)

//--- Funded Account Protection (Clean decimals)
input group "=== FUNDED ACCOUNT PROTECTION ==="
input int      DailyProfitTarget = 700;      // Daily profit target ($)
input int      DailyLossLimit = 100;         // Daily loss limit ($)
input int      MaxOpenPositions = 2;         // Maximum total open positions
input int      MaxFloatingLoss = 50;         // Maximum floating loss ($)
input int      MaxFloatingProfit = 30;       // Maximum floating profit ($)
input int      MaxMarginUsage = 50;          // Maximum margin usage (%)
input int      MinutesDelayBetweenTrades = 10; // Minutes between trades (anti-HFT)

// Custom timeframe enum
enum ETimeFrame
{
    TF_CURRENT = PERIOD_CURRENT, // CURRENT
    TF_M1 = PERIOD_M1,          // 1 MIN
    TF_M5 = PERIOD_M5,          // 5 MIN
    TF_M15 = PERIOD_M15,        // 15 MIN
    TF_M30 = PERIOD_M30,        // 30 MIN
    TF_H1 = PERIOD_H1,          // 1 HOUR
    TF_H4 = PERIOD_H4,          // 4 HOUR
    TF_D1 = PERIOD_D1,          // 1 DAILY
    TF_W1 = PERIOD_W1           // 1 WEEK
};

//--- Simplified Strategy Parameters (Easy to adjust periods, timeframes, alignments)
input group "=== STRATEGY PARAMETERS ==="
input int      FastEMA_Period = 20;          // Fast EMA period (optimizable: 10-30)
input int      HTF_EMA_Period = 50;          // HTF EMA period (optimizable: 30-100)
input ETimeFrame HigherTF = TF_M5;           // Higher timeframe (trend)
input ETimeFrame LowerTF = TF_M1;            // Lower timeframe (entry)
input bool     RequireHTFAlignment = true;   // Require HTF trend alignment
input bool     CloseOppositeTrades = true;   // Close opposite direction trades per symbol

//--- SIMPLIFIED: Dollar-Based Risk Management (Clean decimals)
input group "=== DOLLAR-BASED RISK MANAGEMENT ==="
input double   FixedLot = 0.01;              // Fixed lot size
input int      TakeProfitDollar = 50;        // Take profit ($)
input int      StopLossDollar = 3;           // Stop loss ($)
input int      TrailingStopDollar = 5;       // Trailing stop ($) | Set 0 to disable
input int      TrailingStopStepsDollar = 2;  // Trailing stop steps ($) | Set 0 to disable
input int      TrailingStopAtBreakevenDollar = 3; // Trailing stop at breakeven ($) | Set 0 to disable

//--- Symbol Loss Protection (Per-symbol pause after losses)
input group "=== SYMBOL LOSS PROTECTION ==="
input int      MaxConsecutiveLosses = 3;     // Max losses before pause
input int      SymbolPauseHours = 1;         // Pause duration (hours)
input bool     EnableSymbolPause = true;     // Enable symbol pause system

//--- OLD PANEL SETTINGS (From old working system)
input group "=== PANEL SETTINGS ==="
input bool     ShowPerformancePanel = true;  // Show performance panel
input int      PanelXPosition = 8;           // Panel X position (pixels)
input int      PanelYPosition = 20;          // Panel Y position (pixels)
input int      PanelWidth = 600;             // Panel width
input int      PanelHeight = 800;            // Panel height
input color    PanelTextColor = clrBlack;    // Panel text color
input color    PanelBorderColor = clrWhite;  // Panel border color
input color    PanelBackgroundColor = clrLightGray; // Panel background color

//--- ENHANCED UNIVERSAL SYMBOL DETECTION
input group "=== UNIVERSAL SYMBOL AUTO-DETECTION ==="
input bool     TestCurrentSymbolOnly = true; // Test current symbol only (recommended for backtesting)
input bool     AutoDetectAllSymbols = true;  // Auto-detect ALL available symbols (overrides individual settings)
input bool     EnableForexPairs = true;      // Enable/Disable ALL Forex Pairs
input bool     EnableCrypto = true;          // Enable/Disable ALL Crypto
input bool     EnableIndices = true;         // Enable/Disable ALL Indices
input bool     EnableMetals = true;          // Enable/Disable ALL Metals
input bool     EnableStocks = true;          // Enable/Disable ALL Stocks
input bool     EnableCommodities = true;     // Enable/Disable ALL Commodities
input int      MaxSymbolsToProcess = 50;     // Maximum symbols to process (performance limit)

//--- Forex Major and Minor Pairs (Add/remove bool inputs here for new symbols)
input group "=== FOREX MAJOR AND MINOR PAIRS ==="
input bool     Trade_AUDUSD = true;
input bool     Trade_CHFJPY = true;
input bool     Trade_EURNZD = true;
input bool     Trade_EURUSD = true;
input bool     Trade_GBPJPY = true;
input bool     Trade_GBPNZD = true;
input bool     Trade_USDCAD = true;
input bool     Trade_USDJPY = true;

//--- Metals (Add/remove here)
input group "=== METALS ==="
input bool     Trade_XAGUSD = true;          // Silver
input bool     Trade_XAUUSD = true;          // Gold

//--- Crypto (Add/remove here)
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

//--- Indices (Add/remove here)
input group "=== INDICES ==="
input bool     Trade_AUS200 = true;          // Australia 200 - Asia-Pacific, commodity-driven
input bool     Trade_GER30  = true;          // Germany 30 - strongest EU leader
input bool     Trade_HKIND  = true;          // Hong Kong Index - China/HK sentiment
input bool     Trade_UK100  = true;          // UK 100 - GBP, oil exposure, UK-specific
input bool     Trade_US100  = true;          // NASDAQ - tech-heavy, unique vs S&P/Dow

//--- Backtesting Optimization
input group "=== BACKTESTING OPTIMIZATION ==="
input int      MaxCandlesInChart = 300;      // Max candles to keep in charts during backtesting

//--- OLD SYSTEM VARIABLES (Performance & tester safety from old code)
input group "=== PERFORMANCE & TESTER SAFETY ==="
input bool     EnableTesterSafeMode = true;
input int      MaxSymbolsPerSlice = 10;
input int      SliceIntervalMs = 50;
input int      PanelUpdateIntervalMs = 200;
input int      IndicatorWarmupBars = 200;
input bool     OpenChartsInVisualMode = false;

//--- System Settings (Magic number, etc.)
input group "=== SYSTEM SETTINGS ==="
input int      MagicNumber = 123456789;      // Magic Number (random acceptable number)

// Operational
int g_MagicNumber = 0;
bool trailingEnabled = false; // Calculated at init

//--- Global Variables (Do not modify directly; use functions)
CTrade         m_trade;
CPositionInfo  m_position;
CAccountInfo   m_account;

// Symbol structure (Simplified trailing stop data)
struct OneChartSymbol
{
    string name;             // Base name (e.g., "EURUSD")
    string brokerSymbol;     // Actual broker symbol (e.g., "EURUSDm", "XAUUSD.FIX")
    bool enabled;
    bool available;
    bool tradingPaused;
    datetime pauseUntil;
    
    // Indicators
    int lowerTF_ema;
    int higherTF_ema;
    
    // Performance
    int consecutiveLosses;
    int totalTrades;
    int winningTrades;
    double totalProfit;
    double winRate;
    
    // Position with Simple Trailing Stop
    bool hasPosition;
    ulong positionTicket;
    datetime lastTradeTime;
    double entryPrice;
    double currentSL;
    double currentTP;
    double positionLotSize;  // Track actual lot size
    
    // Simple Trailing Stop Data
    bool trailingActive;
    
    // Trend tracking
    datetime lastBullishCross;
    datetime lastBearishCross;
    
    int symbolType; // 0=Forex Major, 1=Forex Minor, 2=Metal, 3=Crypto, 4=Index, 5=Stock, 6=Commodity
    
    long chartId;   // For visual mode
};

OneChartSymbol symbols[200]; // Increased capacity for auto-detection
int activeSymbols = 0;

// Performance variables
double dailyStartBalance = 0.0;
double currentDailyProfit = 0.0;
double currentDailyLoss = 0.0;
double totalFloatingPnL = 0.0;
bool dailyTargetReached = false;
bool dailyLossLimitReached = false;
bool emergencyStopActive = false;
bool floatingProfitLimitReached = false;

int totalOpenPositions = 0;
datetime lastTradeTime = 0;
datetime lastDailyReset = 0;

// OLD PANEL SYSTEM VARIABLES (Exactly from old working code)
string panelName = "OneChartPerformancePanel";
bool panelCreated = false;
double overallWinRate = 0.0;
int totalTradesAll = 0;
int totalWinsAll = 0;
double totalProfitAll = 0.0;

// Scheduler from old system
int sliceNextIndex = 0;
ulong lastSliceTsUs = 0;
ulong lastPanelTsUs = 0;

// Weekly performance (Extensible)
struct DayPerf
{
    string day;
    int trades;
    int wins;
    double pnl;
};
DayPerf week[7] = {{"Monday",0,0,0.0},{"Tuesday",0,0,0.0},{"Wednesday",0,0,0.0},{"Thursday",0,0,0.0},{"Friday",0,0,0.0},{"Saturday",0,0,0.0},{"Sunday",0,0,0.0}};

// EMA arrays
double emaFastArr[3];
double htfEmaArr[3];

//+------------------------------------------------------------------+
//| MQL5-safe uppercase helper                                       |
//+------------------------------------------------------------------+
string ToUpperSafe(string value)
{
    string result = value;
    StringToUpper(result);
    return result;
}

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    // Magic number: Generate random based on account number if MagicNumber is 0
    if(MagicNumber == 0)
    {
        long accountNumber = AccountInfoInteger(ACCOUNT_LOGIN);
        g_MagicNumber = (int)(accountNumber % 999999);
        if(g_MagicNumber == 0) g_MagicNumber = 627627;
    }
    else
    {
        g_MagicNumber = MagicNumber;
    }

    // SIMPLIFIED: Determine if trailing is enabled
    trailingEnabled = (TrailingStopDollar > 0);

    // Initialize balance
    dailyStartBalance = m_account.Balance();
    lastDailyReset = TimeCurrent();
    
    // ENHANCED: Initialize symbols with universal detection
    InitializeUniversalSymbolDetection();
    
    if(activeSymbols == 0)
    {
        Print("❌ No symbols available on this broker!");
        return INIT_FAILED;
    }
    
    // Initialize indicators (Modular)
    if(!InitializeSimplifiedIndicators())
    {
        Print("❌ Failed to initialize simplified indicators");
        return INIT_FAILED;
    }
    
    // Trade setup
    m_trade.SetExpertMagicNumber(g_MagicNumber);
    m_trade.SetMarginMode();
    m_trade.SetTypeFillingBySymbol(_Symbol);
    
    // Load performance (Extendable)
    LoadWeeklyPerformance();
    
    // Setup chart optimization for backtesting
    if(MQLInfoInteger(MQL_TESTER))
    {
        SetupBacktestingOptimization();
    }
    
    // Visual mode charts (Optional, skip in tester)
    if(OpenChartsInVisualMode && MQLInfoInteger(MQL_VISUAL_MODE))
    {
        for(int i = 0; i < activeSymbols; i++)
        {
            long cid = ChartOpen(symbols[i].brokerSymbol, (ENUM_TIMEFRAMES)LowerTF);
            if(cid > 0)
            {
                symbols[i].chartId = cid;
                ChartSetInteger(cid, CHART_MODE, CHART_CANDLES);
                ChartSetInteger(cid, CHART_COLOR_CANDLE_BULL, clrGreen);
                ChartSetInteger(cid, CHART_COLOR_CHART_UP, clrGreen);
                ChartSetInteger(cid, CHART_COLOR_CANDLE_BEAR, clrRed);
                ChartSetInteger(cid, CHART_COLOR_CHART_DOWN, clrRed);
                ChartSetInteger(cid, CHART_VISIBLE_BARS, MaxCandlesInChart);
                ChartSetInteger(cid, CHART_SHIFT, true);
                ChartSetInteger(cid, CHART_AUTOSCROLL, true);
                ChartIndicatorAdd(cid, 0, symbols[i].lowerTF_ema);
                ChartIndicatorAdd(cid, 0, symbols[i].higherTF_ema);
                ChartRedraw(cid);
            }
        }
    }
    
    // OLD PANEL CREATION (From working old system)
    if(ShowPerformancePanel && !(EnableTesterSafeMode && MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)))
        CreatePerformancePanel();
    
    Print("🎯 UNIVERSAL SYMBOL AUTO-DETECTION BOT ACTIVATED!");
    Print("📊 Account: ", AccountInfoInteger(ACCOUNT_LOGIN), " | Magic: ", g_MagicNumber);
    Print("📊 Managing ", activeSymbols, " symbols (Universal Detection: ", (AutoDetectAllSymbols ? "ON" : "OFF"), ")");
    Print("⚙️ Strategy: Fast EMA(", FastEMA_Period, ") + HTF EMA(", HTF_EMA_Period, ")");
    Print("💰 Fixed Lot: ", FixedLot, " | TP: $", TakeProfitDollar, " | SL: $", StopLossDollar);
    if(trailingEnabled)
    {
        string stepTxt = (TrailingStopStepsDollar > 0) ? "$" + IntegerToString(TrailingStopStepsDollar) : "DISABLED";
        string beTxt = (TrailingStopAtBreakevenDollar > 0) ? "$" + IntegerToString(TrailingStopAtBreakevenDollar) : "DISABLED";
        Print("🚀 SIMPLE TRAILING STOP: Activates at $", TrailingStopDollar, " profit | Step: ", stepTxt, " | Breakeven at: ", beTxt);
    }
    else
    {
        Print("⚠️ TRAILING STOP: DISABLED (Set TrailingStop>0 to enable)");
    }
    Print("🕐 Trading Hours: ", StartTradingTime, " - ", StopTradingTime);
    Print("💰 Daily Target: $", DailyProfitTarget, " | Loss Limit: $", DailyLossLimit);
    if(MQLInfoInteger(MQL_TESTER)) Print("🧪 BACKTEST MODE: Use TestCurrentSymbolOnly=true for single symbol testing");
    
    return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| ENHANCED: Universal Symbol Detection System                      |
//+------------------------------------------------------------------+
void InitializeUniversalSymbolDetection()
{
    activeSymbols = 0;
    
    if(TestCurrentSymbolOnly)
    {
        AddUniversalSymbol(_Symbol, DetermineSymbolType(_Symbol));
        Print("📊 Mode: Current Symbol Only - ", _Symbol);
        return;
    }
    
    if(AutoDetectAllSymbols)
    {
        Print("🔍 UNIVERSAL AUTO-DETECTION: Scanning ALL broker symbols...");
        AutoDetectBrokerSymbols();
    }
    else
    {
        Print("📋 Manual Symbol Selection Mode");
        InitializeManualSymbols();
    }
    
    Print("✅ Symbol detection complete: ", activeSymbols, " symbols loaded");
    PrintSymbolSummary();
}

//+------------------------------------------------------------------+
//| Auto-detect all broker symbols with pattern matching            |
//+------------------------------------------------------------------+
void AutoDetectBrokerSymbols()
{
    int totalBrokerSymbols = SymbolsTotal(true);
    int processed = 0;
    
    Print("🔍 Scanning ", totalBrokerSymbols, " broker symbols...");
    
    for(int i = 0; i < totalBrokerSymbols && activeSymbols < MaxSymbolsToProcess; i++)
    {
        string brokerSymbol = SymbolName(i, true);
        if(brokerSymbol == "") continue;
        
        // Skip already processed symbols
        if(IsSymbolAlreadyAdded(brokerSymbol)) continue;
        
        int symbolType = DetermineSymbolType(brokerSymbol);
        string baseName = ExtractBaseName(brokerSymbol);
        
        // Check if this symbol type is enabled
        if(!IsSymbolTypeEnabled(symbolType)) continue;
        
        // Verify symbol is tradeable
        if(!IsSymbolTradeable(brokerSymbol)) continue;
        
        // Add symbol with enhanced validation
        if(AddUniversalSymbolWithValidation(baseName, brokerSymbol, symbolType))
        {
            processed++;
            Print("🎯 Auto-detected: ", baseName, " -> ", brokerSymbol, " (", GetSymbolTypeName(symbolType), ")");
        }
    }
    
    Print("✅ Auto-detection complete: ", processed, " symbols added from ", totalBrokerSymbols, " available");
}

//+------------------------------------------------------------------+
//| Manual symbol initialization (fallback mode)                    |
//+------------------------------------------------------------------+
void InitializeManualSymbols()
{
    // Forex (A-Z sorted)
    if(EnableForexPairs)
    {
        if(Trade_AUDUSD) AddUniversalSymbol("AUDUSD", 0);
        if(Trade_CHFJPY) AddUniversalSymbol("CHFJPY", 1);
        if(Trade_EURNZD) AddUniversalSymbol("EURNZD", 1);
        if(Trade_EURUSD) AddUniversalSymbol("EURUSD", 0);
        if(Trade_GBPJPY) AddUniversalSymbol("GBPJPY", 1);
        if(Trade_GBPNZD) AddUniversalSymbol("GBPNZD", 1);
        if(Trade_USDCAD) AddUniversalSymbol("USDCAD", 0);
        if(Trade_USDJPY) AddUniversalSymbol("USDJPY", 0);
    }
    
    // Metals (A-Z sorted)
    if(EnableMetals)
    {
        if(Trade_XAGUSD) AddUniversalSymbol("XAGUSD", 2);
        if(Trade_XAUUSD) AddUniversalSymbol("XAUUSD", 2);
    }
    
    // Crypto (A-Z sorted)
    if(EnableCrypto)
    {
        if(Trade_ADAUSD) AddUniversalSymbol("ADAUSD", 3);
        if(Trade_BNBUSD) AddUniversalSymbol("BNBUSD", 3);
        if(Trade_BTCUSD) AddUniversalSymbol("BTCUSD", 3);
        if(Trade_DOTUSD) AddUniversalSymbol("DOTUSD", 3);
        if(Trade_ETHUSD) AddUniversalSymbol("ETHUSD", 3);
        if(Trade_LTCUSD) AddUniversalSymbol("LTCUSD", 3);
        if(Trade_SOLUSD) AddUniversalSymbol("SOLUSD", 3);
        if(Trade_XMRUSD) AddUniversalSymbol("XMRUSD", 3);
        if(Trade_XRPUSD) AddUniversalSymbol("XRPUSD", 3);
    }
    
    // Indices (A-Z sorted)
    if(EnableIndices)
    {
        if(Trade_AUS200) AddUniversalSymbol("AUS200", 4);
        if(Trade_GER30) AddUniversalSymbol("GER30", 4);
        if(Trade_HKIND) AddUniversalSymbol("HKIND", 4);
        if(Trade_UK100) AddUniversalSymbol("UK100", 4);
        if(Trade_US100) AddUniversalSymbol("US100", 4);
    }
}

//+------------------------------------------------------------------+
//| Enhanced universal symbol addition with validation              |
//+------------------------------------------------------------------+
bool AddUniversalSymbolWithValidation(string baseName, string brokerSymbol, int symbolType)
{
    if(activeSymbols >= 200) return false;
    if(baseName == "" || brokerSymbol == "") return false;
    
    // Additional validation for auto-detected symbols
    double bid = SymbolInfoDouble(brokerSymbol, SYMBOL_BID);
    double ask = SymbolInfoDouble(brokerSymbol, SYMBOL_ASK);
    
    if(bid <= 0 || ask <= 0) return false;
    if(ask <= bid) return false; // Invalid spread
    
    // Check minimum volume requirements
    double minVol = SymbolInfoDouble(brokerSymbol, SYMBOL_VOLUME_MIN);
    double maxVol = SymbolInfoDouble(brokerSymbol, SYMBOL_VOLUME_MAX);
    
    if(minVol <= 0 || maxVol <= 0) return false;
    if(FixedLot < minVol || FixedLot > maxVol) return false;
    
    return AddUniversalSymbol(baseName, symbolType, brokerSymbol);
}

//+------------------------------------------------------------------+
//| Universal symbol addition (Enhanced with auto-detection support)|
//+------------------------------------------------------------------+
bool AddUniversalSymbol(string baseName, int symbolType, string forceBrokerSymbol = "")
{
    if(activeSymbols >= 200) return false;
    
    string brokerSymbol = (forceBrokerSymbol != "") ? forceBrokerSymbol : FindUniversalBrokerSymbol(baseName);
    if(brokerSymbol == "") 
    {
        if(!AutoDetectAllSymbols) Print("⚠️ Symbol not found: ", baseName);
        return false;
    }
    
    symbols[activeSymbols].name = baseName;
    symbols[activeSymbols].brokerSymbol = brokerSymbol;
    symbols[activeSymbols].enabled = true;
    symbols[activeSymbols].available = true;
    symbols[activeSymbols].tradingPaused = false;
    symbols[activeSymbols].consecutiveLosses = 0;
    symbols[activeSymbols].totalTrades = 0;
    symbols[activeSymbols].winningTrades = 0;
    symbols[activeSymbols].totalProfit = 0.0;
    symbols[activeSymbols].winRate = 0.0;
    symbols[activeSymbols].hasPosition = false;
    symbols[activeSymbols].lastTradeTime = 0;
    symbols[activeSymbols].lastBullishCross = 0;
    symbols[activeSymbols].lastBearishCross = 0;
    symbols[activeSymbols].symbolType = symbolType;
    symbols[activeSymbols].chartId = 0;
    
    // Initialize simple trailing stop data
    symbols[activeSymbols].trailingActive = false;
    symbols[activeSymbols].positionLotSize = 0.0;
    
    if(!AutoDetectAllSymbols) Print("✅ Added symbol: ", baseName, " -> ", brokerSymbol);
    activeSymbols++;
    return true;
}

//+------------------------------------------------------------------+
//| ENHANCED: Universal broker symbol finder with ALL variations    |
//+------------------------------------------------------------------+
string FindUniversalBrokerSymbol(string baseName)
{
    string upperBase = ToUpperSafe(baseName);
    
    // 1. Exact match (case sensitive)
    if(SymbolSelect(baseName, true)) return baseName;
    
    // 2. Exact match (uppercase)
    if(SymbolSelect(upperBase, true)) return upperBase;
    
    // 3. COMPREHENSIVE suffix/prefix combinations for ALL broker types
    string allVariations[] = {
        // Standard suffixes
        ".r", "r", ".m", "m", ".c", "c", ".pro", "pro", ".ecn", "ecn", 
        ".raw", "raw", ".cash", "Cash", ".ae", "ae", ".std", "std", ".i", "i", 
        ".micro", ".mini", ".cad", "cad", ".eur", "eur", ".gbp", "gbp",
        
        // NEW: Extended broker-specific variations
        ".FIX", ".fix", ".V", ".v", ".AZ", ".az", ".LP", ".lp", ".MT5", ".mt5",
        ".STP", ".stp", ".ECN", ".Prime", ".prime", ".VIP", ".vip", ".ZERO", ".zero",
        ".IC", ".ic", ".XM", ".xm", ".FXPRO", ".fxpro", ".PEPPERSTONE", ".pepperstone",
        
        // Numeric variations
        "_1", "_2", "_3", ".1", ".2", ".3", "1", "2", "3",
        
        // Regional variations
        ".eu", ".us", ".uk", ".au", ".jp", ".hk", ".sg", ".za", ".nz",
        ".EU", ".US", ".UK", ".AU", ".JP", ".HK", ".SG", ".ZA", ".NZ",
        
        // Special broker formats
        "_fix", "_raw", "_stp", "_ecn", "_pro", "_mini", "_micro",
        "_FIX", "_RAW", "_STP", "_ECN", "_PRO", "_MINI", "_MICRO"
    };
    
    // Test all suffix combinations (base + suffix)
    for(int i = 0; i < ArraySize(allVariations); i++)
    {
        string testSymbol = baseName + allVariations[i];
        if(SymbolSelect(testSymbol, true)) return testSymbol;
        
        // Also try uppercase base + suffix
        string upperTest = upperBase + allVariations[i];
        if(SymbolSelect(upperTest, true)) return upperTest;
    }
    
    // 4. Special broker-specific symbol mappings (common aliases)
    string specialMappings[][2] = {
        {"XAUUSD", "GOLD"}, {"XAUUSD", "GOLDUSD"}, {"XAUUSD", "XAU"},
        {"XAGUSD", "SILVER"}, {"XAGUSD", "SILVERUSD"}, {"XAGUSD", "XAG"},
        {"US100", "NAS100"}, {"US100", "NASDAQ"}, {"US100", "NDX"},
        {"GER30", "DAX30"}, {"GER30", "DAX"}, {"GER30", "DE30"},
        {"UK100", "FTSE100"}, {"UK100", "FTSE"}, {"UK100", "UKX"},
        {"AUS200", "ASX200"}, {"AUS200", "AS51"},
        {"BTCUSD", "BITCOIN"}, {"BTCUSD", "BTC"},
        {"ETHUSD", "ETHEREUM"}, {"ETHUSD", "ETH"}
    };
    
    for(int i = 0; i < ArraySize(specialMappings) / 2; i++)
    {
        if(upperBase == ToUpperSafe(specialMappings[i][0]))
        {
            if(SymbolSelect(specialMappings[i][1], true)) return specialMappings[i][1];
            
            // Try special mapping with all suffixes too
            for(int j = 0; j < ArraySize(allVariations); j++)
            {
                string specialTest = specialMappings[i][1] + allVariations[j];
                if(SymbolSelect(specialTest, true)) return specialTest;
            }
        }
    }
    
    // 5. ADVANCED: Fuzzy search - find ANY symbol containing the base name
    int totalSymbols = SymbolsTotal(true);
    for(int i = 0; i < totalSymbols; i++)
    {
        string brokerSym = SymbolName(i, true);
        string upperBrokerSym = ToUpperSafe(brokerSym);
        
        // Check if broker symbol contains our base name (fuzzy matching)
        if(StringFind(upperBrokerSym, upperBase) >= 0)
        {
            // Additional validation: ensure it's close enough (not too different)
            if(StringLen(brokerSym) <= StringLen(baseName) + 10) // Reasonable length limit
            {
                if(SymbolSelect(brokerSym, true)) 
                {
                    Print("🔍 Fuzzy match found: ", baseName, " -> ", brokerSym);
                    return brokerSym;
                }
            }
        }
    }
    
    // 6. LAST RESORT: Pattern matching for partial names
    for(int i = 0; i < totalSymbols; i++)
    {
        string brokerSym = SymbolName(i, true);
        string upperBrokerSym = ToUpperSafe(brokerSym);
        
        // Check if our base name is at the START of broker symbol
        if(StringFind(upperBrokerSym, upperBase) == 0)
        {
            if(SymbolSelect(brokerSym, true)) 
            {
                Print("🎯 Pattern match: ", baseName, " -> ", brokerSym);
                return brokerSym;
            }
        }
    }
    
    if(!AutoDetectAllSymbols) Print("❌ No universal match found for: ", baseName);
    return "";
}

//+------------------------------------------------------------------+
//| Determine symbol type from broker symbol name                   |
//+------------------------------------------------------------------+
int DetermineSymbolType(string brokerSymbol)
{
    string upper = ToUpperSafe(brokerSymbol);
    
    // Extract core symbol name (remove common suffixes for analysis)
    string core = upper;
    string suffixesToRemove[] = {".FIX", ".V", ".AZ", ".LP", ".MT5", ".R", ".M", ".C", ".PRO", ".ECN", ".RAW", ".STP"};
    for(int i = 0; i < ArraySize(suffixesToRemove); i++)
    {
        int pos = StringFind(core, suffixesToRemove[i]);
        if(pos > 0) core = StringSubstr(core, 0, pos);
    }
    
    // Metals (Precious metals - highest priority)
    if(StringFind(core, "XAU") >= 0 || StringFind(core, "GOLD") >= 0) return 2;
    if(StringFind(core, "XAG") >= 0 || StringFind(core, "SILVER") >= 0) return 2;
    if(StringFind(core, "XPD") >= 0 || StringFind(core, "PALLADIUM") >= 0) return 2;
    if(StringFind(core, "XPT") >= 0 || StringFind(core, "PLATINUM") >= 0) return 2;
    
    // Crypto (Cryptocurrency pairs)
    string cryptoSymbols[] = {"BTC", "ETH", "ADA", "BNB", "DOT", "LTC", "SOL", "XMR", "XRP", "DOGE", "LINK", "UNI", "AVAX"};
    for(int i = 0; i < ArraySize(cryptoSymbols); i++)
    {
        if(StringFind(core, cryptoSymbols[i]) >= 0) return 3;
    }
    
    // Indices (Stock indices)
    string indexSymbols[] = {"US100", "NAS100", "NASDAQ", "GER30", "DAX", "UK100", "FTSE", "AUS200", "ASX", "SPX", "DJI", "NDX"};
    for(int i = 0; i < ArraySize(indexSymbols); i++)
    {
        if(StringFind(core, indexSymbols[i]) >= 0) return 4;
    }
    
    // Commodities (Oil, Gas, Agricultural)
    string commoditySymbols[] = {"OIL", "WTI", "BRENT", "GAS", "WHEAT", "CORN", "SUGAR", "COFFEE", "COCOA"};
    for(int i = 0; i < ArraySize(commoditySymbols); i++)
    {
        if(StringFind(core, commoditySymbols[i]) >= 0) return 6;
    }
    
    // Stocks (Individual company stocks)
    if(StringLen(core) <= 5 && StringFind(core, "USD") < 0 && StringFind(core, "EUR") < 0 && StringFind(core, "GBP") < 0)
    {
        // Likely a stock symbol (short name, no major currency)
        return 5;
    }
    
    // Forex Major Pairs (USD combinations)
    string majorPairs[] = {"EURUSD", "GBPUSD", "USDCHF", "USDJPY", "USDCAD", "AUDUSD", "NZDUSD"};
    for(int i = 0; i < ArraySize(majorPairs); i++)
    {
        if(core == majorPairs[i]) return 0;
    }
    
    // Check if it contains USD and is likely forex (Forex Minor/Cross)
    if(StringFind(core, "USD") >= 0 || StringFind(core, "EUR") >= 0 || 
       StringFind(core, "GBP") >= 0 || StringFind(core, "JPY") >= 0 ||
       StringFind(core, "CHF") >= 0 || StringFind(core, "CAD") >= 0 ||
       StringFind(core, "AUD") >= 0 || StringFind(core, "NZD") >= 0)
    {
        return 1; // Forex Minor/Cross
    }
    
    // Default to Forex Minor if unsure
    return 1;
}

//+------------------------------------------------------------------+
//| Extract base name from broker symbol                            |
//+------------------------------------------------------------------+
string ExtractBaseName(string brokerSymbol)
{
    string base = brokerSymbol;
    
    // Remove common suffixes to get base name
    string suffixes[] = {".FIX", ".fix", ".V", ".v", ".AZ", ".az", ".LP", ".lp", 
                        ".MT5", ".mt5", ".R", ".r", ".M", ".m", ".C", ".c", 
                        ".PRO", ".pro", ".ECN", ".ecn", ".RAW", ".raw", ".STP", ".stp"};
    
    for(int i = 0; i < ArraySize(suffixes); i++)
    {
        int pos = StringFind(base, suffixes[i]);
        if(pos > 0)
        {
            base = StringSubstr(base, 0, pos);
            break;
        }
    }
    
    return base;
}

//+------------------------------------------------------------------+
//| Check if symbol type is enabled                                 |
//+------------------------------------------------------------------+
bool IsSymbolTypeEnabled(int symbolType)
{
    switch(symbolType)
    {
        case 0: // Forex Major
        case 1: // Forex Minor
            return EnableForexPairs;
        case 2: // Metals
            return EnableMetals;
        case 3: // Crypto
            return EnableCrypto;
        case 4: // Indices
            return EnableIndices;
        case 5: // Stocks
            return EnableStocks;
        case 6: // Commodities
            return EnableCommodities;
        default:
            return false;
    }
}

//+------------------------------------------------------------------+
//| Check if symbol is tradeable                                    |
//+------------------------------------------------------------------+
bool IsSymbolTradeable(string symbol)
{
    // Check if symbol supports trading
    long tradeMode = SymbolInfoInteger(symbol, SYMBOL_TRADE_MODE);
    if(tradeMode == SYMBOL_TRADE_MODE_DISABLED) return false;
    
    // Check market status
    datetime marketTime = (datetime)SymbolInfoInteger(symbol, SYMBOL_TIME);
    if(marketTime == 0) return false;
    
    // Check if we have basic price data
    double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
    double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
    
    return (bid > 0 && ask > 0 && ask > bid);
}

//+------------------------------------------------------------------+
//| Check if symbol is already added                                |
//+------------------------------------------------------------------+
bool IsSymbolAlreadyAdded(string brokerSymbol)
{
    for(int i = 0; i < activeSymbols; i++)
    {
        if(symbols[i].brokerSymbol == brokerSymbol) return true;
    }
    return false;
}

//+------------------------------------------------------------------+
//| Print symbol detection summary                                  |
//+------------------------------------------------------------------+
void PrintSymbolSummary()
{
    int counts[7] = {0}; // Count by type
    
    for(int i = 0; i < activeSymbols; i++)
    {
        if(symbols[i].symbolType >= 0 && symbols[i].symbolType < 7)
            counts[symbols[i].symbolType]++;
    }
    
    Print("📈 SYMBOL SUMMARY:");
    Print("   Forex Major: ", counts[0], " | Forex Minor: ", counts[1]);
    Print("   Metals: ", counts[2], " | Crypto: ", counts[3]);
    Print("   Indices: ", counts[4], " | Stocks: ", counts[5]);
    Print("   Commodities: ", counts[6]);
    Print("🎯 Total Active: ", activeSymbols, " symbols");
    
    // Show first few symbols as examples
    Print("🔍 Sample detected symbols:");
    for(int i = 0; i < MathMin(activeSymbols, 10); i++)
    {
        Print("   ", symbols[i].name, " -> ", symbols[i].brokerSymbol, " (", GetSymbolTypeName(symbols[i].symbolType), ")");
    }
    if(activeSymbols > 10) Print("   ... and ", (activeSymbols - 10), " more");
}

//+------------------------------------------------------------------+
//| Setup backtesting optimization                                  |
//+------------------------------------------------------------------+
void SetupBacktestingOptimization()
{
    // Set chart properties for better performance
    ChartSetInteger(0, CHART_AUTOSCROLL, false);
    ChartSetInteger(0, CHART_SHIFT, false);
    ChartSetInteger(0, CHART_MODE, CHART_CANDLES);
    ChartSetInteger(0, CHART_FOREGROUND, true);
    
    // Set candle colors
    ChartSetInteger(0, CHART_COLOR_CANDLE_BULL, clrGreen);
    ChartSetInteger(0, CHART_COLOR_CANDLE_BEAR, clrRed);
    ChartSetInteger(0, CHART_COLOR_CHART_UP, clrGreen);
    ChartSetInteger(0, CHART_COLOR_CHART_DOWN, clrRed);
    
    // Limit visible bars for performance
    int totalBars = iBars(_Symbol, (ENUM_TIMEFRAMES)LowerTF);
    int startBar = MathMax(0, totalBars - MaxCandlesInChart);
    ChartSetInteger(0, CHART_FIRST_VISIBLE_BAR, startBar);
    
    Print("📊 Backtesting optimization applied: Max ", MaxCandlesInChart, " candles");
}

//+------------------------------------------------------------------+
//| Initialize indicators (Modular)                                  |
//+------------------------------------------------------------------+
bool InitializeSimplifiedIndicators()
{
    for(int i = 0; i < activeSymbols; i++)
    {
        string symbol = symbols[i].brokerSymbol;
        symbols[i].lowerTF_ema = iMA(symbol, (ENUM_TIMEFRAMES)LowerTF, FastEMA_Period, 0, MODE_EMA, PRICE_CLOSE);
        symbols[i].higherTF_ema = iMA(symbol, (ENUM_TIMEFRAMES)HigherTF, HTF_EMA_Period, 0, MODE_EMA, PRICE_CLOSE);
        
        if(symbols[i].lowerTF_ema == INVALID_HANDLE || symbols[i].higherTF_ema == INVALID_HANDLE)
        {
            Print("❌ Failed to initialize indicators for ", symbol);
            return false;
        }
    }
    return true;
}

//+------------------------------------------------------------------+
//| OLD PANEL LOAD WEEKLY PERFORMANCE (From old working system)      |
//+------------------------------------------------------------------+
void LoadWeeklyPerformance()
{
    for(int d = 0; d < 7; d++)
    {
        week[d].trades = 0;
        week[d].wins = 0;
        week[d].pnl = 0.0;
    }

    MqlDateTime tm;
    TimeToStruct(TimeCurrent(), tm);
    int days_from_mon = tm.day_of_week - 1;
    datetime week_start = TimeCurrent() - days_from_mon * 86400 - tm.hour * 3600 - tm.min * 60 - tm.sec;

    HistorySelect(week_start, TimeCurrent() + 86400);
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
//| OLD PANEL CREATION (Exactly from old working system)             |
//+------------------------------------------------------------------+
void CreatePerformancePanel()
{
    ObjectDelete(0, panelName);
    if(ObjectCreate(0, panelName, OBJ_RECTANGLE_LABEL, 0, 0, 0))
    {
        ObjectSetInteger(0, panelName, OBJPROP_XDISTANCE, PanelXPosition);
        ObjectSetInteger(0, panelName, OBJPROP_YDISTANCE, PanelYPosition);
        ObjectSetInteger(0, panelName, OBJPROP_XSIZE, PanelWidth);
        ObjectSetInteger(0, panelName, OBJPROP_YSIZE, PanelHeight);
        ObjectSetInteger(0, panelName, OBJPROP_BGCOLOR, PanelBackgroundColor);
        ObjectSetInteger(0, panelName, OBJPROP_BORDER_COLOR, PanelBorderColor);
        ObjectSetInteger(0, panelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
        ObjectSetInteger(0, panelName, OBJPROP_STYLE, STYLE_SOLID);
        ObjectSetInteger(0, panelName, OBJPROP_WIDTH, 2);
        ObjectSetInteger(0, panelName, OBJPROP_BACK, false);
        ObjectSetInteger(0, panelName, OBJPROP_SELECTABLE, false);
        ObjectSetInteger(0, panelName, OBJPROP_SELECTED, false);
        ObjectSetInteger(0, panelName, OBJPROP_HIDDEN, true);
        panelCreated = true;
    }
}

//+------------------------------------------------------------------+
//| OLD PANEL THROTTLED UPDATE (From old working system)             |
//+------------------------------------------------------------------+
void TryUpdatePanelThrottled()
{
    if(!ShowPerformancePanel || !panelCreated) return;
    ulong nowUs = GetMicrosecondCount();
    if(nowUs - lastPanelTsUs < (ulong)PanelUpdateIntervalMs * 1000) return;
    lastPanelTsUs = nowUs;
    UpdatePerformancePanel();
}

//+------------------------------------------------------------------+
//| ENHANCED PANEL UPDATE (With universal symbol info)              |
//+------------------------------------------------------------------+
void UpdatePerformancePanel()
{
    if(!ShowPerformancePanel || !panelCreated) return;
    for(int i = 0; i < 200; i++) ObjectDelete(0, panelName + "_text_" + IntegerToString(i));

    double totalPnL = currentDailyProfit - currentDailyLoss;
    if(IncludeFloatingPnL) totalPnL += totalFloatingPnL;

    int yOffset = PanelYPosition + 10;
    int lineHeight = 17;
    int ln = 0;

    CreatePanelText("🎯 UNIVERSAL SYMBOL AUTO-DETECTION BOT", ln++, yOffset, lineHeight, 12, true);
    CreatePanelText("Account: " + IntegerToString((int)AccountInfoInteger(ACCOUNT_LOGIN)) + "   Magic: " + IntegerToString(g_MagicNumber), ln++, yOffset, lineHeight, 9, false);
    CreatePanelText("Mode: " + (AutoDetectAllSymbols ? "AUTO-DETECT ALL" : "MANUAL SELECT") + " | " + (TestCurrentSymbolOnly ? "CURRENT ONLY" : "MULTI-SYMBOL"), ln++, yOffset, lineHeight, 9, true);
    CreatePanelText("TF: " + EnumToString((ENUM_TIMEFRAMES)LowerTF) +
                    "  EMA(" + IntegerToString(FastEMA_Period) + "/" + IntegerToString(HTF_EMA_Period) + ")", ln++, yOffset, lineHeight, 9, false);
    CreatePanelText("TP: $" + IntegerToString(TakeProfitDollar) + " | SL: $" + IntegerToString(StopLossDollar) + " | Lot: " + DoubleToString(FixedLot, 2), ln++, yOffset, lineHeight, 9, true);
    if(trailingEnabled)
    {
        string stepTxt = (TrailingStopStepsDollar > 0) ? "$" + IntegerToString(TrailingStopStepsDollar) : "OFF";
        string beTxt = (TrailingStopAtBreakevenDollar > 0) ? "$" + IntegerToString(TrailingStopAtBreakevenDollar) : "OFF";
        CreatePanelText("🚀 SIMPLE TRAILING: Act $" + IntegerToString(TrailingStopDollar) + " | Step " + stepTxt + " | BE " + beTxt, ln++, yOffset, lineHeight, 9, true);
    }
    else
    {
        CreatePanelText("❌ TRAILING: DISABLED", ln++, yOffset, lineHeight, 9, true);
    }
    CreatePanelText("Hours: " + StartTradingTime + " - " + StopTradingTime, ln++, yOffset, lineHeight, 9, false);
    CreatePanelText("", ln++, yOffset, lineHeight, 8, false);

    CreatePanelText("Daily P&L: $" + DoubleToString(totalPnL, 2) + "  Floating: $" + DoubleToString(totalFloatingPnL, 2), ln++, yOffset, lineHeight, 10, true);
    CreatePanelText("Positions: " + IntegerToString(totalOpenPositions) + "/" + IntegerToString(MaxOpenPositions) + "  WinRate: " + DoubleToString(overallWinRate, 1) + "%", ln++, yOffset, lineHeight, 10, true);
    
    // Enhanced symbol type counts
    int counts[7] = {0};
    for(int i = 0; i < activeSymbols; i++) counts[symbols[i].symbolType]++;
    CreatePanelText("Types: FX(" + IntegerToString(counts[0] + counts[1]) + ") Metals(" + IntegerToString(counts[2]) + 
                   ") Crypto(" + IntegerToString(counts[3]) + ") Indices(" + IntegerToString(counts[4]) + 
                   ") Stocks(" + IntegerToString(counts[5]) + ") Commodities(" + IntegerToString(counts[6]) + ")", ln++, yOffset, lineHeight, 9, false);

    string status = "ACTIVE";
    if(trailingEnabled) status += " - SIMPLE TRAILING";
    else status += " - FIXED TP/SL";
    if(dailyTargetReached) status = "DAILY TARGET REACHED";
    else if(dailyLossLimitReached) status = "DAILY LOSS LIMIT HIT";
    CreatePanelText("Status: " + status, ln++, yOffset, lineHeight, 10, true);

    CreatePanelText("Time: " + TimeToString(TimeCurrent(), TIME_MINUTES), ln++, yOffset, lineHeight, 8, false);

    // Active symbols count with trailing info
    int actCount = 0;
    int trailingCount = 0;
    for(int i = 0; i < activeSymbols; i++) 
    {
        if(!symbols[i].tradingPaused) actCount++;
        if(symbols[i].hasPosition && symbols[i].trailingActive) trailingCount++;
    }
    CreatePanelText("Active Symbols: " + IntegerToString(actCount) + " / " + IntegerToString(activeSymbols) + " | Trailing: " + IntegerToString(trailingCount), ln++, yOffset, lineHeight, 10, true);

    // Symbols list with trailing status (show first 15 for space)
    CreatePanelText("Symbols Performance (Top 15):", ln++, yOffset, lineHeight, 10, true);
    for(int i = 0; i < MathMin(activeSymbols, 15); i++)
    {
        string stat = symbols[i].tradingPaused ? "Paused" : "Active";
        if(symbols[i].hasPosition && symbols[i].trailingActive) stat += " (T)";
        CreatePanelText(symbols[i].name + " -> " + symbols[i].brokerSymbol + " | " + stat + " | P/L: " + DoubleToString(symbols[i].totalProfit, 2) + " | WR: " + DoubleToString(symbols[i].winRate, 1) + "%", ln++, yOffset, lineHeight, 8, false);
    }
    if(activeSymbols > 15) CreatePanelText("... and " + IntegerToString(activeSymbols - 15) + " more symbols", ln++, yOffset, lineHeight, 8, false);

    // Total P/L
    CreatePanelText("Total P/L All: " + DoubleToString(totalProfitAll, 2), ln++, yOffset, lineHeight, 10, true);

    // Weekly report (compact)
    CreatePanelText("Weekly Report: Day | Trades | WinRate | PnL", ln++, yOffset, lineHeight, 9, true);
    for(int d = 0; d < 7; d++)
    {
        double wr = (week[d].trades > 0) ? (double)week[d].wins / week[d].trades * 100.0 : 0.0;
        CreatePanelText(week[d].day + " | " + IntegerToString(week[d].trades) + " | " + DoubleToString(wr, 1) + "% | " + DoubleToString(week[d].pnl, 2), ln++, yOffset, lineHeight, 8, false);
    }

    ChartRedraw();
}

//+------------------------------------------------------------------+
//| OLD PANEL CREATE TEXT (Exactly from old working system)          |
//+------------------------------------------------------------------+
void CreatePanelText(string text, int lineNumber, int yOffset, int lineHeight, int fontSize, bool bold)
{
    string obj = panelName + "_text_" + IntegerToString(lineNumber);
    if(ObjectCreate(0, obj, OBJ_LABEL, 0, 0, 0))
    {
        ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, PanelXPosition + 10);
        ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, yOffset + (lineNumber * lineHeight));
        ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
        ObjectSetInteger(0, obj, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
        ObjectSetString(0, obj, OBJPROP_TEXT, text);
        ObjectSetString(0, obj, OBJPROP_FONT, bold ? "Arial Bold" : "Arial");
        ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, fontSize);
        ObjectSetInteger(0, obj, OBJPROP_COLOR, PanelTextColor);
        ObjectSetInteger(0, obj, OBJPROP_BACK, false);
        ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
        ObjectSetInteger(0, obj, OBJPROP_SELECTED, false);
        ObjectSetInteger(0, obj, OBJPROP_HIDDEN, true);
    }
}

//+------------------------------------------------------------------+
//| ENHANCED TICK FUNCTION (With simple trailing stop management)   |
//+------------------------------------------------------------------+
void OnTick()
{
    if(!IsTradingTime()) return;
    
    CheckDailyReset();
    UpdateOneChartAccountStatus();
    
    if(CheckOneChartDailyLimits()) { TryUpdatePanelThrottled(); return; }
    if(CheckFloatingLimits()) { TryUpdatePanelThrottled(); return; }
    if(CheckStrictMarginSafety()) { TryUpdatePanelThrottled(); return; }
    
    // MANAGE SIMPLE TRAILING STOPS
    if(trailingEnabled) ManageSimpleTrailingStops();
    
    if(totalOpenPositions >= MaxOpenPositions) 
    {
        TryUpdatePanelThrottled();
        return;
    }
    
    if(!CanPlaceQualityTrade()) return;
    
    ProcessOneChartSymbolsSequentially();
    
    // OLD PANEL UPDATE THROTTLING
    TryUpdatePanelThrottled();
}

//+------------------------------------------------------------------+
//| NEW: SIMPLE DOLLAR-BASED TRAILING STOP MANAGEMENT               |
//+------------------------------------------------------------------+
void ManageSimpleTrailingStops()
{
    for(int i = 0; i < activeSymbols; i++)
    {
        // Ensure the position still exists by selecting by ticket; fall back to select by symbol if needed
        bool posSelected = false;
        if(symbols[i].positionTicket > 0)
            posSelected = PositionSelectByTicket(symbols[i].positionTicket);
        if(!posSelected)
            posSelected = PositionSelect(symbols[i].brokerSymbol);
        
        if(posSelected)
        {
            string symbol = PositionGetString(POSITION_SYMBOL);
            if(symbol != symbols[i].brokerSymbol) continue;
            if((int)PositionGetInteger(POSITION_MAGIC) != g_MagicNumber) continue;

            double currentProfit = PositionGetDouble(POSITION_PROFIT);
            bool isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
            double currentSL = PositionGetDouble(POSITION_SL);
            double currentTP = PositionGetDouble(POSITION_TP);
            double actualLotSize = PositionGetDouble(POSITION_VOLUME);
            double entryPriceLive = PositionGetDouble(POSITION_PRICE_OPEN);

            // Ensure we keep our local caches in sync
            symbols[i].hasPosition = true;
            symbols[i].positionTicket = (ulong)PositionGetInteger(POSITION_TICKET);
            if(entryPriceLive > 0) symbols[i].entryPrice = entryPriceLive;
            symbols[i].currentTP = currentTP;
            symbols[i].positionLotSize = actualLotSize;

            // Dollar secured by the new trailing logic:
            // 1) If TrailingStopAtBreakevenDollar > 0, first move SL to breakeven at that profit.
            // 2) After trailing is active, TrailingStopStepsDollar moves SL by dollar steps.
            // 3) If TrailingStopStepsDollar = 0, only first breakeven/original first activation is used.
            double targetSecureDollar = -1.0;
            string trailReason = "";

            // First breakeven protection
            if(TrailingStopAtBreakevenDollar > 0 && currentProfit >= TrailingStopAtBreakevenDollar)
            {
                targetSecureDollar = 0.0; // breakeven
                trailReason = "BREAKEVEN";
            }

            // Main trailing activation and step movement
            if(currentProfit >= TrailingStopDollar)
            {
                double stepSecureDollar = -1.0;

                if(TrailingStopStepsDollar > 0)
                {
                    double baseProfit = (TrailingStopAtBreakevenDollar > 0) ? (double)TrailingStopAtBreakevenDollar : (double)TrailingStopDollar;

                    if(currentProfit >= baseProfit)
                    {
                        int completedSteps = (int)MathFloor((currentProfit - baseProfit) / (double)TrailingStopStepsDollar);
                        if(completedSteps < 0) completedSteps = 0;

                        stepSecureDollar = completedSteps * (double)TrailingStopStepsDollar;

                        // Preserve old first activation behavior when breakeven setting is disabled
                        if(TrailingStopAtBreakevenDollar <= 0 && stepSecureDollar < 1.0)
                            stepSecureDollar = 1.0;
                    }
                    else if(TrailingStopAtBreakevenDollar <= 0)
                    {
                        stepSecureDollar = 1.0;
                    }
                }
                else
                {
                    // Step disabled: only first activation works
                    if(!symbols[i].trailingActive)
                        stepSecureDollar = (TrailingStopAtBreakevenDollar > 0) ? 0.0 : 1.0;
                }

                if(stepSecureDollar > targetSecureDollar)
                {
                    targetSecureDollar = stepSecureDollar;
                    trailReason = (TrailingStopStepsDollar > 0) ? "STEP" : "FIRST";
                }
            }

            if(targetSecureDollar >= 0.0)
            {
                // Calculate new SL using actual lot size from live data
                double newSL = CalculatePriceFromDollarRisk(symbol, symbols[i].entryPrice, targetSecureDollar, actualLotSize, isBuy);

                // Normalize to symbol digits and ensure SL is a valid price
                int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
                double tick_size = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
                if(tick_size <= 0) tick_size = SymbolInfoDouble(symbol, SYMBOL_POINT);
                newSL = NormalizeDouble(newSL, digits);

                // If current SL is 0 (not set by broker), allow setting it for the first time,
                // otherwise require directional improvement.
                bool allowFirstSL = (currentSL == 0.0);
                bool isBetter = IsValidTrailingUpdate(isBuy, newSL, currentSL);

                // Additional sanity: For BUY, SL must be less than current Bid; for SELL, SL must be greater than current Ask
                double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
                double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
                bool priceOk = isBuy ? (newSL < bid) : (newSL > ask);

                if((allowFirstSL || isBetter) && priceOk && newSL > 0)
                {
                    // Use PositionModify(symbol, sl, tp) form
                    if(m_trade.PositionModify(symbol, newSL, currentTP))
                    {
                        symbols[i].currentSL = newSL;
                        symbols[i].trailingActive = true;

                        string securedTxt = (targetSecureDollar <= 0.0) ? "BREAKEVEN" : "$" + DoubleToString(targetSecureDollar, 2);
                        Print("🚀 TRAILING UPDATE (", trailReason, "): ", symbols[i].name,
                              " | Secured: ", securedTxt,
                              " | Current: $", NormalizeDouble(currentProfit, 2),
                              " | NewSL: ", DoubleToString(newSL, digits));
                    }
                    else
                    {
                        Print("❌ Failed trailing update for ", symbols[i].name, " | Error: ", GetLastError());
                    }
                }
            }
        }
        else
        {
            // Position was closed
            symbols[i].hasPosition = false;
            symbols[i].trailingActive = false;
        }
    }
}

//+------------------------------------------------------------------+
//| Check if trailing stop update is valid                           |
//+------------------------------------------------------------------+
bool IsValidTrailingUpdate(bool isBuy, double newSL, double currentSL)
{
    if(currentSL == 0.0) return true; // allow first SL set
    if(isBuy)
    {
        return (newSL > currentSL); // For BUY, SL should move up
    }
    else
    {
        return (newSL < currentSL); // For SELL, SL should move down
    }
}

//+------------------------------------------------------------------+
//| Trading time check (Modular)                                     |
//+------------------------------------------------------------------+
bool IsTradingTime()
{
    string startParts[2], stopParts[2];
    StringSplit(StartTradingTime, ':', startParts);
    StringSplit(StopTradingTime, ':', stopParts);
    
    int startH = (int)StringToInteger(startParts[0]);
    int startM = (int)StringToInteger(startParts[1]);
    int stopH = (int)StringToInteger(stopParts[0]);
    int stopM = (int)StringToInteger(stopParts[1]);
    
    MqlDateTime tm;
    TimeToStruct(TimeTradeServer(), tm);
    
    int currentMinutes = tm.hour * 60 + tm.min;
    int startMinutes = startH * 60 + startM;
    int stopMinutes = stopH * 60 + stopM;
    
    if(startMinutes == stopMinutes) return true;
    
    if(startMinutes < stopMinutes)
        return (currentMinutes >= startMinutes && currentMinutes < stopMinutes);
    else
        return (currentMinutes >= startMinutes || currentMinutes < stopMinutes);
}

//+------------------------------------------------------------------+
//| Update account status (Optimized)                                |
//+------------------------------------------------------------------+
void UpdateOneChartAccountStatus()
{
    double currentBalance = m_account.Balance();
    currentDailyProfit = MathMax(0, currentBalance - dailyStartBalance + totalFloatingPnL);
    currentDailyLoss = MathMax(0, dailyStartBalance - currentBalance - totalFloatingPnL);
    
    totalFloatingPnL = 0.0;
    totalOpenPositions = 0;
    
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(m_position.SelectByIndex(i) && m_position.Magic() == g_MagicNumber)
        {
            totalFloatingPnL += m_position.Profit();
            totalOpenPositions++;
        }
    }
    
    // Update position tracking for symbols
    for(int i = 0; i < activeSymbols; i++)
    {
        if(symbols[i].hasPosition)
        {
            bool stillThere = false;
            if(symbols[i].positionTicket > 0)
                stillThere = PositionSelectByTicket(symbols[i].positionTicket);
            if(!stillThere)
                stillThere = PositionSelect(symbols[i].brokerSymbol);
            if(!stillThere)
            {
                symbols[i].hasPosition = false;
                symbols[i].trailingActive = false;
            }
        }
    }
    
    UpdateOverallPerformance();
}

//+------------------------------------------------------------------+
//| Update overall performance (Modular)                             |
//+------------------------------------------------------------------+
void UpdateOverallPerformance()
{
    totalTradesAll = 0;
    totalWinsAll = 0;
    totalProfitAll = 0.0;
    
    for(int i = 0; i < activeSymbols; i++)
    {
        totalTradesAll += symbols[i].totalTrades;
        totalWinsAll += symbols[i].winningTrades;
        totalProfitAll += symbols[i].totalProfit;
        
        if(symbols[i].totalTrades > 0)
            symbols[i].winRate = (double)symbols[i].winningTrades / symbols[i].totalTrades * 100.0;
    }
    
    if(totalTradesAll > 0)
        overallWinRate = (double)totalWinsAll / totalTradesAll * 100.0;
}

//+------------------------------------------------------------------+
//| Check daily limits (Modular)                                     |
//+------------------------------------------------------------------+
bool CheckOneChartDailyLimits()
{
    double totalPnL = currentDailyProfit - currentDailyLoss;
    if(IncludeFloatingPnL) totalPnL += totalFloatingPnL;
    
    if(totalPnL >= DailyProfitTarget && !dailyTargetReached && AutoStopOnTarget)
    {
        dailyTargetReached = true;
        CloseAllPositions("DAILY TARGET ACHIEVED");
        Print("🎯 DAILY TARGET REACHED! Total P&L: $", NormalizeDouble(totalPnL, 2));
        return true;
    }
    
    if(totalPnL <= -DailyLossLimit && !dailyLossLimitReached && AutoStopOnLoss)
    {
        dailyLossLimitReached = true;
        CloseAllPositions("DAILY LOSS LIMIT HIT");
        Print("🛑 DAILY LOSS LIMIT REACHED! Total P&L: $", NormalizeDouble(totalPnL, 2));
        return true;
    }
    
    return (dailyTargetReached || dailyLossLimitReached);
}

//+------------------------------------------------------------------+
//| Check floating limits (Modular)                                  |
//+------------------------------------------------------------------+
bool CheckFloatingLimits()
{
    if(totalFloatingPnL <= -MaxFloatingLoss && !emergencyStopActive)
    {
        emergencyStopActive = true;
        CloseAllPositions("FLOATING LOSS LIMIT");
        Print("🚨 FLOATING LOSS LIMIT HIT: $", NormalizeDouble(totalFloatingPnL, 2));
        return true;
    }
    
    if(totalFloatingPnL >= MaxFloatingProfit && !floatingProfitLimitReached)
    {
        floatingProfitLimitReached = true;
        CloseAllPositions("FLOATING PROFIT LIMIT REACHED");
        Print("💰 FLOATING PROFIT LIMIT REACHED: $", NormalizeDouble(totalFloatingPnL, 2));
        return true;
    }
    
    if(floatingProfitLimitReached && totalFloatingPnL < MaxFloatingProfit * 0.8)
    {
        floatingProfitLimitReached = false;
        Print("✅ Floating profit limit reset");
    }
    
    return false;
}

//+------------------------------------------------------------------+
//| Check margin safety (Modular)                                    |
//+------------------------------------------------------------------+
bool CheckStrictMarginSafety()
{
    double equity = m_account.Equity();
    double margin = m_account.Margin();
    if(margin > 0)
    {
        double marginUsed = (margin / equity) * 100.0;
        if(marginUsed > MaxMarginUsage && !emergencyStopActive)
        {
            emergencyStopActive = true;
            CloseAllPositions("MARGIN SAFETY");
            Print("🚨 MARGIN LIMIT EXCEEDED: ", NormalizeDouble(marginUsed, 1), "%");
            return true;
        }
    }
    return false;
}

//+------------------------------------------------------------------+
//| Quality trade check (Modular)                                    |
//+------------------------------------------------------------------+
bool CanPlaceQualityTrade()
{
    return (TimeCurrent() - lastTradeTime >= MinutesDelayBetweenTrades * 60);
}

//+------------------------------------------------------------------+
//| Process symbols (Optimized sequential)                           |
//+------------------------------------------------------------------+
void ProcessOneChartSymbolsSequentially()
{
    static int currentSymbolIndex = 0;
    static datetime lastProcessTime = 0;
    
    if(TimeCurrent() - lastProcessTime < 15) return;
    
    if(currentSymbolIndex >= activeSymbols) currentSymbolIndex = 0;
    
    if(symbols[currentSymbolIndex].enabled && symbols[currentSymbolIndex].available)
        ProcessSimplifiedSymbol(currentSymbolIndex);
    
    currentSymbolIndex++;
    lastProcessTime = TimeCurrent();
}

//+------------------------------------------------------------------+
//| Process symbol (Updated: Removed hasPosition early return, added close opposite) |
//+------------------------------------------------------------------+
void ProcessSimplifiedSymbol(int symbolIndex)
{
    if(IsSymbolPaused(symbolIndex)) return;
    if(TimeCurrent() - symbols[symbolIndex].lastTradeTime < MinutesDelayBetweenTrades * 60 * 2) return;
    
    string symbol = symbols[symbolIndex].brokerSymbol;
    
    double lowerTF_ema[], higherTF_ema[];
    if(CopyBuffer(symbols[symbolIndex].lowerTF_ema, 0, 0, 4, lowerTF_ema) <= 0) return;
    if(CopyBuffer(symbols[symbolIndex].higherTF_ema, 0, 0, 4, higherTF_ema) <= 0) return;
    
    ArraySetAsSeries(lowerTF_ema, true);
    ArraySetAsSeries(higherTF_ema, true);
    
    double currentClose = iClose(symbol, (ENUM_TIMEFRAMES)LowerTF, 1);
    double previousClose = iClose(symbol, (ENUM_TIMEFRAMES)LowerTF, 2);
    double htfClose = iClose(symbol, (ENUM_TIMEFRAMES)HigherTF, 1);
    
    if(currentClose <= 0 || previousClose <= 0 || htfClose <= 0) return;
    
    int htfTrend = 0;
    if(htfClose > higherTF_ema[1]) htfTrend = 1;
    else if(htfClose < higherTF_ema[1]) htfTrend = -1;
    
    bool bullishCross = false, bearishCross = false;
    datetime currentBarTime = iTime(symbol, (ENUM_TIMEFRAMES)LowerTF, 1);
    
    if(currentClose > lowerTF_ema[1] && previousClose <= lowerTF_ema[2])
    {
        if(symbols[symbolIndex].lastBullishCross != currentBarTime)
        {
            symbols[symbolIndex].lastBullishCross = currentBarTime;
            bullishCross = true;
        }
    }
    
    if(currentClose < lowerTF_ema[1] && previousClose >= lowerTF_ema[2])
    {
        if(symbols[symbolIndex].lastBearishCross != currentBarTime)
        {
            symbols[symbolIndex].lastBearishCross = currentBarTime;
            bearishCross = true;
        }
    }
    
    // Handle crosses
    if(bullishCross)
    {
        Print("🟢 ", symbol, " - Price crossed ABOVE EMA(", FastEMA_Period, ") | HTF: ", (htfTrend > 0 ? "BULL✅" : htfTrend < 0 ? "BEAR❌" : "NEUT➡️"));
        
        if(RequireHTFAlignment && htfTrend <= 0)
        {
            Print("⚠️ ", symbol, " - BUY ignored: HTF not bullish");
            return;
        }
        
        if(symbols[symbolIndex].hasPosition && CloseOppositeTrades)
        {
            if(PositionSelectByTicket(symbols[symbolIndex].positionTicket) && PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_SELL)
            {
                m_trade.PositionClose(symbols[symbolIndex].positionTicket);
                Print("🔄 Closed opposite SELL for ", symbol);
                symbols[symbolIndex].hasPosition = false;
                symbols[symbolIndex].trailingActive = false;
            }
        }
        
        if(!symbols[symbolIndex].hasPosition)
        {
            ExecuteSimpleTrailingTrade(symbolIndex, 1, htfTrend);
        }
    }
    
    if(bearishCross)
    {
        Print("🔴 ", symbol, " - Price crossed BELOW EMA(", FastEMA_Period, ") | HTF: ", (htfTrend > 0 ? "BULL❌" : htfTrend < 0 ? "BEAR✅" : "NEUT➡️"));
        
        if(RequireHTFAlignment && htfTrend >= 0)
        {
            Print("⚠️ ", symbol, " - SELL ignored: HTF not bearish");
            return;
        }
        
        if(symbols[symbolIndex].hasPosition && CloseOppositeTrades)
        {
            if(PositionSelectByTicket(symbols[symbolIndex].positionTicket) && PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
            {
                m_trade.PositionClose(symbols[symbolIndex].positionTicket);
                Print("🔄 Closed opposite BUY for ", symbol);
                symbols[symbolIndex].hasPosition = false;
                symbols[symbolIndex].trailingActive = false;
            }
        }
        
        if(!symbols[symbolIndex].hasPosition)
        {
            ExecuteSimpleTrailingTrade(symbolIndex, -1, htfTrend);
        }
    }
}

//+------------------------------------------------------------------+
//| SIMPLIFIED: Execute trade with simple trailing capability        |
//+------------------------------------------------------------------+
void ExecuteSimpleTrailingTrade(int symbolIndex, int signal, int htfTrend)
{
    string symbol = symbols[symbolIndex].brokerSymbol;
    double ask = SymbolInfoDouble(symbol, SYMBOL_ASK);
    double bid = SymbolInfoDouble(symbol, SYMBOL_BID);
    
    double lotSize = FixedLot;
    double minLot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
    double maxLot = SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
    if(minLot == 0) minLot = 0.01;
    if(maxLot == 0) maxLot = 100.0;
    lotSize = MathMax(minLot, MathMin(maxLot, lotSize));
    
    double slPrice = 0, tpPrice = 0;
    bool isBuy = (signal > 0);
    
    string stepInfo = (TrailingStopStepsDollar > 0) ? " STEP:$" + IntegerToString(TrailingStopStepsDollar) : " STEP:OFF";
    string beInfo = (TrailingStopAtBreakevenDollar > 0) ? " BE:$" + IntegerToString(TrailingStopAtBreakevenDollar) : " BE:OFF";
    string trailInfo = trailingEnabled ? " | TRAIL: $" + IntegerToString(TrailingStopDollar) + stepInfo + beInfo : " | FIXED TP/SL";
    
    if(isBuy)
    {
        slPrice = CalculatePriceFromDollarRisk(symbol, ask, -StopLossDollar, lotSize, true);
        tpPrice = CalculatePriceFromDollarRisk(symbol, ask, TakeProfitDollar, lotSize, true);
        
        if(m_trade.Buy(lotSize, symbol, ask, slPrice, tpPrice, "SIMPLE-BUY TP:" + IntegerToString(TakeProfitDollar) + " SL:" + IntegerToString(StopLossDollar)))
        {
            // Get the real position ticket from the last deal
            ulong deal_ticket = m_trade.ResultDeal();
            ulong pos_ticket = 0;
            if(deal_ticket > 0)
            {
                if(HistoryDealSelect(deal_ticket))
                    pos_ticket = (ulong)HistoryDealGetInteger(deal_ticket, DEAL_POSITION_ID);
            }
            // As a fallback, select by symbol to get ticket
            if(pos_ticket == 0)
            {
                if(PositionSelect(symbol))
                    pos_ticket = (ulong)PositionGetInteger(POSITION_TICKET);
            }

            symbols[symbolIndex].hasPosition = (pos_ticket > 0);
            symbols[symbolIndex].positionTicket = pos_ticket;
            symbols[symbolIndex].entryPrice = ask;
            symbols[symbolIndex].currentSL = slPrice;
            symbols[symbolIndex].currentTP = tpPrice;
            symbols[symbolIndex].lastTradeTime = TimeCurrent();
            symbols[symbolIndex].totalTrades++;
            symbols[symbolIndex].positionLotSize = lotSize;
            symbols[symbolIndex].trailingActive = false;
            lastTradeTime = TimeCurrent();
            
            Print("✅ SIMPLE BUY: ", symbol, " @ ", NormalizeDouble(ask, 5), " | TP: $", TakeProfitDollar, " | SL: $", StopLossDollar, trailInfo, " | PosTicket=", (long)pos_ticket);
            
            // Add visual arrow for BUY trade
            if(MQLInfoInteger(MQL_VISUAL_MODE) && symbols[symbolIndex].chartId > 0)
            {
                CreateTradeArrow(symbols[symbolIndex].chartId, symbol, ask, "BUY_" + IntegerToString(symbols[symbolIndex].totalTrades), true);
            }
        }
    }
    else
    {
        slPrice = CalculatePriceFromDollarRisk(symbol, bid, -StopLossDollar, lotSize, false);
        tpPrice = CalculatePriceFromDollarRisk(symbol, bid, TakeProfitDollar, lotSize, false);
        
        if(m_trade.Sell(lotSize, symbol, bid, slPrice, tpPrice, "SIMPLE-SELL TP:" + IntegerToString(TakeProfitDollar) + " SL:" + IntegerToString(StopLossDollar)))
        {
            // Get the real position ticket from the last deal
            ulong deal_ticket = m_trade.ResultDeal();
            ulong pos_ticket = 0;
            if(deal_ticket > 0)
            {
                if(HistoryDealSelect(deal_ticket))
                    pos_ticket = (ulong)HistoryDealGetInteger(deal_ticket, DEAL_POSITION_ID);
            }
            if(pos_ticket == 0)
            {
                if(PositionSelect(symbol))
                    pos_ticket = (ulong)PositionGetInteger(POSITION_TICKET);
            }

            symbols[symbolIndex].hasPosition = (pos_ticket > 0);
            symbols[symbolIndex].positionTicket = pos_ticket;
            symbols[symbolIndex].entryPrice = bid;
            symbols[symbolIndex].currentSL = slPrice;
            symbols[symbolIndex].currentTP = tpPrice;
            symbols[symbolIndex].lastTradeTime = TimeCurrent();
            symbols[symbolIndex].totalTrades++;
            symbols[symbolIndex].positionLotSize = lotSize;
            symbols[symbolIndex].trailingActive = false;
            lastTradeTime = TimeCurrent();
            
            Print("✅ SIMPLE SELL: ", symbol, " @ ", NormalizeDouble(bid, 5), " | TP: $", TakeProfitDollar, " | SL: $", StopLossDollar, trailInfo, " | PosTicket=", (long)pos_ticket);
            
            // Add visual arrow for SELL trade
            if(MQLInfoInteger(MQL_VISUAL_MODE) && symbols[symbolIndex].chartId > 0)
            {
                CreateTradeArrow(symbols[symbolIndex].chartId, symbol, bid, "SELL_" + IntegerToString(symbols[symbolIndex].totalTrades), false);
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Create trade arrow on chart                                     |
//+------------------------------------------------------------------+
void CreateTradeArrow(long chart, string symbol, double price, string name, bool isBuy)
{
    string objName = "TradeArrow_" + name + "_" + IntegerToString(TimeCurrent());
    
    if(ObjectCreate(chart, objName, OBJ_ARROW, 0, TimeCurrent(), price))
    {
        ObjectSetInteger(chart, objName, OBJPROP_ARROWCODE, isBuy ? 233 : 234); // Up/Down arrows
        ObjectSetInteger(chart, objName, OBJPROP_COLOR, isBuy ? clrGreen : clrRed);
        ObjectSetInteger(chart, objName, OBJPROP_WIDTH, 3);
        ObjectSetString(chart, objName, OBJPROP_TEXT, isBuy ? "BUY" : "SELL");
        ObjectSetInteger(chart, objName, OBJPROP_BACK, false);
        ObjectSetInteger(chart, objName, OBJPROP_SELECTABLE, false);
        ObjectSetInteger(chart, objName, OBJPROP_HIDDEN, true);
        ChartRedraw(chart);
    }
}

//+------------------------------------------------------------------+
//| Calculate price from dollar (Fixed for sell)                     |
//+------------------------------------------------------------------+
double CalculatePriceFromDollarRisk(string symbol, double entryPrice, double dollarAmount, double lotSize, bool forBuy)
{
    double tickValue = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
    double tickSize  = SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
    double point     = SymbolInfoDouble(symbol, SYMBOL_POINT);
    int digits       = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
    
    if(tickValue == 0 || (tickSize == 0 && point == 0) || lotSize <= 0 || entryPrice <= 0) return 0.0;

    if(tickSize == 0) tickSize = point;

    // priceDiff in price units: $ / ($ per tick at given lot) * tickSize
    double priceDiff = dollarAmount / (lotSize * tickValue / tickSize);

    double raw = forBuy ? (entryPrice + priceDiff) : (entryPrice - priceDiff);
    return NormalizeDouble(raw, digits);
}

//+------------------------------------------------------------------+
//| Symbol paused check (Modular)                                    |
//+------------------------------------------------------------------+
bool IsSymbolPaused(int symbolIndex)
{
    if(!symbols[symbolIndex].tradingPaused) return false;
    
    if(TimeCurrent() > symbols[symbolIndex].pauseUntil)
    {
        symbols[symbolIndex].tradingPaused = false;
        symbols[symbolIndex].consecutiveLosses = 0;
        return false;
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| Close all (Simplified cleanup)                                  |
//+------------------------------------------------------------------+
void CloseAllPositions(string reason)
{
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(m_position.SelectByIndex(i) && m_position.Magic() == g_MagicNumber)
        {
            m_trade.PositionClose(m_position.Ticket());
        }
    }
    
    for(int i = 0; i < activeSymbols; i++)
    {
        symbols[i].hasPosition = false;
        symbols[i].trailingActive = false;
    }
    Print("🛑 All positions closed: ", reason);
}

//+------------------------------------------------------------------+
//| Daily reset (Simplified)                                        |
//+------------------------------------------------------------------+
void CheckDailyReset()
{
    MqlDateTime timeStruct;
    TimeToStruct(TimeCurrent(), timeStruct);
    
    if(timeStruct.hour == DailyResetHour && TimeCurrent() - lastDailyReset >= 3600)
    {
        dailyStartBalance = m_account.Balance();
        currentDailyProfit = 0.0;
        currentDailyLoss = 0.0;
        dailyTargetReached = false;
        dailyLossLimitReached = false;
        emergencyStopActive = false;
        floatingProfitLimitReached = false;
        lastDailyReset = TimeCurrent();
        
        for(int i = 0; i < activeSymbols; i++)
        {
            symbols[i].tradingPaused = false;
            symbols[i].consecutiveLosses = 0;
            // Keep trailing data for existing positions
        }
        
        // OLD SYSTEM: Reload weekly on daily reset
        LoadWeeklyPerformance();
        
        Print("🔄 Daily reset completed - Universal symbol detection maintained");
    }
}

//+------------------------------------------------------------------+
//| Symbol type name (Enhanced with new types)                      |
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
        case 5: return "Stock";
        case 6: return "Commodity";
        default: return "Unknown";
    }
}

//+------------------------------------------------------------------+
//| SIMPLIFIED Trade transaction tracking                            |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction& trans,
                       const MqlTradeRequest& request,
                       const MqlTradeResult& result)
{
    if(trans.type == TRADE_TRANSACTION_DEAL_ADD)
    {
        ulong deal_ticket = trans.deal;
        if(HistoryDealSelect(deal_ticket) && HistoryDealGetInteger(deal_ticket, DEAL_MAGIC) == g_MagicNumber)
        {
            double profit = HistoryDealGetDouble(deal_ticket, DEAL_PROFIT);
            string dealSymbol = HistoryDealGetString(deal_ticket, DEAL_SYMBOL);
            
            int symbolIndex = -1;
            for(int i = 0; i < activeSymbols; i++)
            {
                if(symbols[i].brokerSymbol == dealSymbol)
                {
                    symbolIndex = i;
                    break;
                }
            }
            
            if(symbolIndex != -1)
            {
                symbols[symbolIndex].totalProfit += profit;
                
                string exitType = "NORMAL";
                if(symbols[symbolIndex].trailingActive && profit > 0)
                {
                    exitType = "SIMPLE-TRAILING";
                }
                
                if(profit > 0)
                {
                    symbols[symbolIndex].winningTrades++;
                    symbols[symbolIndex].consecutiveLosses = 0;
                    Print("✅ PROFIT (", exitType, "): ", symbols[symbolIndex].name, " +$", NormalizeDouble(profit, 2));
                }
                else
                {
                    symbols[symbolIndex].consecutiveLosses++;
                    Print("📉 LOSS: ", symbols[symbolIndex].name, " -$", NormalizeDouble(MathAbs(profit), 2));
                    
                    if(EnableSymbolPause && symbols[symbolIndex].consecutiveLosses >= MaxConsecutiveLosses)
                    {
                        symbols[symbolIndex].tradingPaused = true;
                        symbols[symbolIndex].pauseUntil = TimeCurrent() + SymbolPauseHours * 3600;
                        Print("⏸️ PAUSED: ", symbols[symbolIndex].name, " for ", SymbolPauseHours, " hours");
                    }
                }
                
                symbols[symbolIndex].winRate = (double)symbols[symbolIndex].winningTrades / symbols[symbolIndex].totalTrades * 100.0;
                symbols[symbolIndex].hasPosition = false;
                
                // Reset trailing data
                symbols[symbolIndex].trailingActive = false;
            }
            
            // OLD SYSTEM: Update weekly (FIXED: Proper day indexing)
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
            
            UpdateOneChartAccountStatus();
        }
    }
}

//+------------------------------------------------------------------+
//| Deinit (Enhanced cleanup)                                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    // OLD SYSTEM CLEANUP
    ObjectDelete(0, panelName);
    for(int i = 0; i < 200; i++) ObjectDelete(0, panelName + "_text_" + IntegerToString(i));
    
    for(int i = 0; i < activeSymbols; i++)
    {
        if(symbols[i].lowerTF_ema != INVALID_HANDLE) IndicatorRelease(symbols[i].lowerTF_ema);
        if(symbols[i].higherTF_ema != INVALID_HANDLE) IndicatorRelease(symbols[i].higherTF_ema);
        if(symbols[i].chartId > 0 && !MQLInfoInteger(MQL_TESTER)) ChartClose(symbols[i].chartId);
    }
    
    ChartRedraw();
    
    double totalPnL = currentDailyProfit - currentDailyLoss;
    if(IncludeFloatingPnL) totalPnL += totalFloatingPnL;
    
    Print("🎯 UNIVERSAL SYMBOL AUTO-DETECTION BOT DEACTIVATED");
    Print("📊 Processed ", activeSymbols, " symbols with universal detection");
    Print("💰 Final P&L: $", NormalizeDouble(totalPnL, 2));
    Print("🏆 Win rate: ", NormalizeDouble(overallWinRate, 1), "%");
    if(trailingEnabled)
    {
        string stepTxt = (TrailingStopStepsDollar > 0) ? "$" + IntegerToString(TrailingStopStepsDollar) : "DISABLED";
        string beTxt = (TrailingStopAtBreakevenDollar > 0) ? "$" + IntegerToString(TrailingStopAtBreakevenDollar) : "DISABLED";
        Print("🚀 Simple Trailing: Activated at $", TrailingStopDollar, " profit | Step: ", stepTxt, " | Breakeven: ", beTxt);
    }
    else Print("⚠️ Trailing Stop: DISABLED");
    Print("🔍 Symbol Detection: ", (AutoDetectAllSymbols ? "AUTO (All symbols)" : "MANUAL (Selected only)"));
}
//+------------------------------------------------------------------+