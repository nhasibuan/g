//+------------------------------------------------------------------+
//|                                     EA_HOKKYDJONG_V12_CLEAN.mq4  |
//|         HOKKY V12.0 - Dual-Engine ATR Regime EA (Clean OOP)      |
//|         Refactored from HOKKY V11.0 with Full Adversarial Fixes  |
//+------------------------------------------------------------------+
#property copyright "HOKKY V12.0 Clean Architecture"
#property link      "https://github.com/nhasibuan/HOKKY"
#property version   "12.00"
#property strict

#include <stderror.mqh>

//====================================================================
// 1. DOMAIN ENUMS & CONSTANTS
//====================================================================
enum ENUM_LOT_MODE
  {
   LOT_FIXED               = 0, // Fixed Base Lot
   LOT_MULTIPLIER          = 1, // Geometric Martingale Multiplier
   LOT_RECOVERY            = 2  // Basket-to-Basket Recovery Lot
  };

enum ENUM_DD_MODE
  {
   DD_ACCOUNT              = 0, // Total Account Balance-to-Equity DD
   DD_EA_FLOATING          = 1  // This EA Instance Floating PL DD
  };

enum ENUM_EQUITY_RESET
  {
   EQRESET_LATCHED         = 0, // Manual Reset Required
   EQRESET_COOLDOWN        = 1  // Auto-Release After Cooldown Minutes
  };

enum ENUM_HEDGE_UNIT
  {
   UNIT_MONEY              = 0, // Deposit Currency ($)
   UNIT_PCT_BAL            = 1, // % of Account Balance
   UNIT_PCT_EQ             = 2  // % of Account Equity
  };

enum ENUM_BOOK
  {
   BOOK_CLASSIC            = 0, // Low-ADX Mean-Reversion Grid
   BOOK_PENDULUM           = 1, // High-ADX Alternating Hedge Grid
   BOOK_COUNT              = 2
  };

enum ENUM_CLOSE_MODE
  {
   CLOSE_NONE              = 0,
   CLOSE_SIDE              = 1,
   CLOSE_ALL               = 2
  };

enum ENUM_EA_STATE
  {
   EA_STARTING             = 0,
   EA_WAIT_ATR             = 1,
   EA_RUNNING              = 2,
   EA_CLOSE_SIDE_PENDING   = 3,
   EA_CLOSE_ALL_PENDING    = 4,
   EA_DD_LATCHED           = 5,
   EA_PROTECTION_FAULT     = 6,
   EA_VERSION_MISMATCH     = 7
  };

enum ENUM_STATE_COMMAND
  {
   STATE_KEEP              = 0,
   STATE_RESET_DD_LATCH    = 1,
   STATE_RESET_RECOVERY    = 2,
   STATE_RESET_SESSION     = 3,
   STATE_RESET_ALL_RISK    = 4
  };

enum ENUM_ALT_GATE_MODE
  {
   ALT_GATE_DISABLED       = 0, // Allow Repeated Trend Entries (Recommended)
   ALT_GATE_PER_BOOK       = 1, // Alternate L0 Per Book Independently
   ALT_GATE_SHARED         = 2  // Legacy Shared Cross-Book L0 Alternation
  };

enum ENUM_BASKET_SL_BUFFER_DIR
  {
   SLBUF_EARLY_CUSHION     = 0, // Trigger Slightly Before Full SL (Safety Cushion)
   SLBUF_EXTRA_ROOM        = 1  // Widen SL Distance by Buffer % (Breathing Room)
  };

#define HOKKY_STATE_SCHEMA         12.0
#define HOKKY_GV_ROOT              "HK12_"
#define DIR_NONE                   -1
#define LOT_EPSILON                0.0000001
#define MAX_CLOSE_ATTEMPTS         3
#define MAX_SEND_ATTEMPTS          3
#define CACHE_REFRESH_SEC          1
#define PROTECTION_REPAIR_OK       60
#define PROTECTION_REPAIR_BAD      5
#define DASHBOARD_THROTTLE_SEC     1
#define WARN_THROTTLE_SEC          300
#define HEARTBEAT_TOUCH_SEC        3600
#define TRAIL_LOG_THROTTLE_SEC     30
#define RECENT_CLOSE_RING_SIZE     128

//====================================================================
// 2. INPUT PARAMETERS (100% .SET COMPATIBLE + HARDENED SAFEGUARDS)
//====================================================================
input string                    InpVersionStamp         = "HOKKY_V10.0";
input int                       InpMagicNumber          = 0;
input int                       InpSlippage             = 5;
input int                       InpExitSlippage         = 50;
input bool                      InpPurgeStateOnInit     = false;
input ENUM_STATE_COMMAND        InpStateCommand         = STATE_KEEP;
input int                       InpStateCommandId       = 0;
input bool                      InpRequireBrokerSL      = true;
input int                       InpLeaseStaleSeconds    = 15;
input bool                      InpBlockOnNetting       = true;

input bool                      InpUseClassicEngine     = true;
input bool                      InpUsePendulumEngine    = true;
input bool                      InpAllowNewBaskets      = true;
input bool                      InpAllowAddons          = true;
input int                       InpLoop                 = 10000;
input int                       InpStartTrade           = 0;
input int                       InpEndTrade             = 24;
input double                    InpMaxSpreadPoints      = 60.0;
input bool                      InpUseSpreadATRCap      = true;
input double                    InpMaxSpreadATR         = 0.35;

input int                       InpATRPeriod            = 14;
input double                    InpDistance             = 3.0;
input double                    InpTP                   = 0.0;
input double                    InpIndivTP              = 2.0;
input double                    InpBasketSL_ATR         = 6.0;
input double                    InpSL                   = 0.0;
input double                    InpHardSL_ATR           = 8.0;

input ENUM_LOT_MODE             InpDbLots               = LOT_MULTIPLIER;
input double                    InpLots                 = 0.01;
input double                    InpMultiplier           = 1.8;
input int                       InpMaxLevel             = 8;
input double                    InpMaxOrderLot          = 0.50;
input double                    InpMaxTotalLots         = 1.00;
input double                    InpMaxRecoveryLot       = 0.10;
input bool                      InpHaltAddonsWhenCapped = true;

input int                       InpClassicMaxLevel      = 6;
input double                    InpClassicLots          = 0.01;
input double                    InpClassicMaxOrderLot   = 0.50;
input int                       InpPendulumMaxLevel     = 6;
input double                    InpPendulumLots         = 0.01;
input double                    InpPendulumMaxOrderLot  = 0.50;

input double                    InpMaxNotionalPerBook   = 150000.0;
input double                    InpMaxNotionalTotal     = 300000.0;

input bool                      InpAllowBothDirections  = true;
input bool                      InpUseHedgeOffset       = true;
input bool                      InpUseDrawdownReduction = true;
input ENUM_HEDGE_UNIT           InpHedgeOffsetUnit      = UNIT_MONEY;
input double                    InpHedgeOffsetMinProfit = 1.0;
input double                    InpHedgeOffsetMaxLoss   = 3.0;
input int                       InpHedgeOffsetCooldown  = 120;

input bool                      InpUseTrailingStop      = true;
input double                    InpTrailStartATR        = 1.5;
input double                    InpTrailDistanceATR     = 0.8;
input int                       InpTrailStepPoints      = 20;

input bool                      InpUseBasketTP          = false;
input bool                      InpUseBasketSL          = true;
input int                       InpMinModifyPoints      = 10;
input double                    InpBasketSLBufferPct    = 0.05;

input ENUM_DD_MODE              InpDDMode               = DD_EA_FLOATING;
input double                    InpMinEquity            = 0.0;
input double                    InpMinMarginLevel       = 200.0;
input double                    InpMaxDrawdownPct       = 10.0;
input double                    InpMaxBasketLossMoney   = 35.0;
input double                    InpMaxSessionDDPct      = 5.0;
input bool                      InpCloseAllOnDDStop     = true;
input ENUM_EQUITY_RESET         InpDDResetMode          = EQRESET_COOLDOWN;
input int                       InpDDCooldownMin        = 120;
input int                       InpMaxCloseFailures     = 20;

input bool                      InpUseADXRegime         = true;
input int                       InpADXPeriod            = 14;
input double                    InpADXThreshold         = 25.0;
input bool                      InpADXUseDI             = true;

input bool                      InpUseTrendFilter       = true;
input bool                      InpTrendFilterAddons    = true;
input int                       InpTrendMA_Period       = 9;
input ENUM_MA_METHOD            InpTrendMA_Method       = MODE_SMMA;
input ENUM_TIMEFRAMES           InpTrendTimeframe       = PERIOD_M5;

input bool                      InpUseQuietHours        = true;
input int                       InpQuietStartHour       = 23;
input int                       InpQuietEndHour         = 1;

input bool                      InpUseDashboard         = true;
input bool                      InpJournalEnabled       = true;
input double                    InpDDReductionMinProfit = 5.0;
input bool                      InpUseRealtimeSessionDD = true;
input bool                      InpCheckNettingAtInit   = true;

// --- V12 Architectural Safeguards (Safe Defaults) ---
input bool                      InpRoundLotsNearest     = true;
input bool                      InpUseOrderCloseBy      = true;                 // Save spread via OrderCloseBy on hedged closes
input bool                      InpStrictMagicMatch     = true;                 // Prevent comment-prefix hijacking across charts
input ENUM_ALT_GATE_MODE        InpAltGateMode          = ALT_GATE_DISABLED;    // Avoid trend-filter deadlock after winning L0
input ENUM_BASKET_SL_BUFFER_DIR InpBasketSLBufferDir    = SLBUF_EXTRA_ROOM;     // Clarify Basket SL buffer sign
input int                       InpPostHarvestHoldSec   = 180;                  // Prevent instant Pendulum re-entry whipsaw

//====================================================================
// 3. VALUE OBJECTS & PURE HELPERS
//====================================================================
struct SOrderRecord
  {
   int               ticket;
   int               type;
   int               level;
   datetime          openTime;
   double            openPrice;
   double            lots;
   double            currentSL;
   double            currentTP;
   double            netPL;
  };

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
class CHokkyUtil
  {
public:
   static int        PositiveHash(const string text)
     {
      uint hash = 5381;
      int  len  = StringLen(text);
      for(int i = 0; i < len; i++)
         hash = hash * 33 + (uint)StringGetCharacter(text, i);
      int positive = (int)(hash & 0x7FFFFFFF);
      return (positive > 0) ? positive : 1;
     }

   static string     BookTag(const int book)
     {
      return (book == BOOK_PENDULUM) ? "PEND" : "CLAS";
     }

   static string     BookName(const int book)
     {
      return (book == BOOK_PENDULUM) ? "PENDULUM" : "CLASSIC";
     }

   static string     BookPrefix(const int book)
     {
      return (book == BOOK_PENDULUM) ? "P" : "C";
     }

   static string     SideText(const int side)
     {
      if(side == OP_BUY)
         return "BUY";
      if(side == OP_SELL)
         return "SELL";
      return "?";
     }

   static string     StateText(const ENUM_EA_STATE s)
     {
      switch(s)
        {
         case EA_STARTING:
            return "STARTING";
         case EA_WAIT_ATR:
            return "WAIT_ATR";
         case EA_RUNNING:
            return "RUNNING";
         case EA_CLOSE_SIDE_PENDING:
            return "CLOSE_SIDE";
         case EA_CLOSE_ALL_PENDING:
            return "CLOSE_ALL";
         case EA_DD_LATCHED:
            return "DD_LATCHED";
         case EA_PROTECTION_FAULT:
            return "PROT_FAULT";
         case EA_VERSION_MISMATCH:
            return "VER_MISMATCH";
        }
      return "UNKNOWN";
     }

   static bool       IsNewerOrder(const datetime candTime, const int candTicket,
                                  const datetime curTime,  const int curTicket)
     {
      if(candTime > curTime)
         return true;
      if(candTime == curTime && candTicket > curTicket)
         return true;
      return false;
     }

   static int        ParseLevelFromComment(const string comment)
     {
      int pos = StringFind(comment, "|L");
      if(pos < 0)
         return -1;
      return (int)StringToInteger(StringSubstr(comment, pos + 2));
     }

   static bool       IsTransientTradeError(const int err)
     {
      switch(err)
        {
         case ERR_SERVER_BUSY:
         case ERR_NO_CONNECTION:
         case ERR_TRADE_TIMEOUT:
         case ERR_PRICE_CHANGED:
         case ERR_OFF_QUOTES:
         case ERR_BROKER_BUSY:
         case ERR_REQUOTE:
         case ERR_TRADE_CONTEXT_BUSY:
         case ERR_TOO_MANY_REQUESTS:
            return true;
        }
      return false;
     }
  };

//====================================================================
// 4. STRUCTURED CSV JOURNAL & THROTTLED LOGGER
//====================================================================
class CHokkyLogger
  {
private:
   int               m_handle;
   string            m_fileName;
   datetime          m_lastFlush;
   datetime          m_lastTrailLog[BOOK_COUNT];
   datetime          m_lastWarn[BOOK_COUNT];

public:
                     CHokkyLogger()
     {
      m_handle    = INVALID_HANDLE;
      m_fileName  = "";
      m_lastFlush = 0;
      for(int b = 0; b < BOOK_COUNT; b++)
        {
         m_lastTrailLog[b] = 0;
         m_lastWarn[b]     = 0;
        }
     }

   void              Init()
     {
      datetime now     = TimeCurrent();
      string   dateStr = TimeToString(now, TIME_DATE);
      string   timeStr = TimeToString(now, TIME_MINUTES | TIME_SECONDS);
      StringReplace(dateStr, ".", "");
      StringReplace(timeStr, ":", "");
      m_fileName = "HOKKY_V12_" + Symbol() + "_" + dateStr + "_" + timeStr + ".csv";
      Open();
     }

   void              Open()
     {
      if(!InpJournalEnabled || IsTesting() || m_handle != INVALID_HANDLE)
         return;
      m_handle = FileOpen(m_fileName, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_SHARE_READ, ';');
      if(m_handle == INVALID_HANDLE)
        {
         Print("HOKKY V12: journal open failed err=", GetLastError(), " file=", m_fileName);
         return;
        }
      FileSeek(m_handle, 0, SEEK_END);
      if(FileSize(m_handle) == 0)
        {
         FileWrite(m_handle,
                   "time", "engine", "action", "ticket", "magic", "symbol",
                   "lots", "price", "sl", "tp", "balance", "equity", "note");
        }
     }

   void              Flush(const bool force)
     {
      if(m_handle == INVALID_HANDLE)
         return;
      if(!force && (TimeCurrent() - m_lastFlush) < 10)
         return;
      m_lastFlush = TimeCurrent();
      FileFlush(m_handle);
     }

   void              Close()
     {
      if(m_handle == INVALID_HANDLE)
         return;
      Flush(true);
      FileClose(m_handle);
      m_handle = INVALID_HANDLE;
     }

   void              LogTrade(const int book, const int magic, const string action,
                              const int ticket, const double lots, const double price,
                              const double sl, const double tp, const string note)
     {
      if(!InpJournalEnabled || IsTesting())
         return;
      Open();
      if(m_handle == INVALID_HANDLE)
         return;
      FileSeek(m_handle, 0, SEEK_END);
      FileWrite(m_handle,
                TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS),
                CHokkyUtil::BookName(book),
                action,
                IntegerToString(ticket),
                IntegerToString(magic),
                Symbol(),
                DoubleToString(lots, 2),
                DoubleToString(price, Digits),
                DoubleToString(sl, Digits),
                DoubleToString(tp, Digits),
                DoubleToString(AccountBalance(), 2),
                DoubleToString(AccountEquity(), 2),
                note);
      Flush(false);
     }

   void              LogTrailThrottled(const int book, const int magic, const int ticket,
                                       const double lots, const double price,
                                       const double sl, const double tp, const string note)
     {
      if((TimeCurrent() - m_lastTrailLog[book]) < TRAIL_LOG_THROTTLE_SEC)
         return;
      m_lastTrailLog[book] = TimeCurrent();
      LogTrade(book, magic, "TRAIL", ticket, lots, price, sl, tp, note);
     }

   void              WarnThrottled(const int book, const string msg)
     {
      if((TimeCurrent() - m_lastWarn[book]) < WARN_THROTTLE_SEC)
         return;
      m_lastWarn[book] = TimeCurrent();
      Print("HOKKY V12 WARN [", CHokkyUtil::BookName(book), "]: ", msg);
     }
  };

//====================================================================
// 5. MARKET CONTEXT & REGIME FILTER SERVICE
//====================================================================
class CMarketContext
  {
private:
   datetime          m_atrChartBarTime;
   datetime          m_atrSourceTime;
   double            m_atr;
   bool              m_atrValid;

   datetime          m_trendBarTime;
   double            m_adx;
   double            m_plusDI;
   double            m_minusDI;
   double            m_trendMA;
   double            m_trendClose;
   bool              m_adxValid;

public:
                     CMarketContext()
     {
      m_atrChartBarTime = 0;
      m_atrSourceTime   = 0;
      m_atr             = 0.0;
      m_atrValid        = false;
      m_trendBarTime    = 0;
      m_adx             = 0.0;
      m_plusDI          = 0.0;
      m_minusDI         = 0.0;
      m_trendMA         = 0.0;
      m_trendClose      = 0.0;
      m_adxValid        = false;
     }

   bool              IsAtrValid()  const { return m_atrValid; }
   bool              IsAdxValid()  const { return m_adxValid; }
   double            GetAtr()    const { return m_atr; }
   double            GetAdx()    const { return m_adx; }

   bool              Update(const bool force)
     {
      bool atrChanged = false;
      datetime chartBar = iTime(Symbol(), Period(), 0);
      if(force || chartBar != m_atrChartBarTime)
        {
         m_atrChartBarTime = chartBar;
         double atrVal = iATR(Symbol(), Period(), InpATRPeriod, 1);
         datetime atrSrc = iTime(Symbol(), Period(), 1);
         if(atrVal > Point * 0.5 && atrSrc > 0)
           {
            atrChanged      = (atrSrc != m_atrSourceTime);
            m_atr           = atrVal;
            m_atrSourceTime = atrSrc;
            m_atrValid      = true;
           }
         else
           {
            m_atrValid = false;
           }
        }

      // Track MTF Trend/ADX timeframe bar independently from chart Period()
      ENUM_TIMEFRAMES trendTF = (InpTrendTimeframe == PERIOD_CURRENT)
                                ? (ENUM_TIMEFRAMES)Period()
                                : InpTrendTimeframe;
      datetime trendBar = iTime(Symbol(), trendTF, 0);
      if(force || trendBar != m_trendBarTime)
        {
         m_trendBarTime = trendBar;
         double adxVal  = iADX(Symbol(), trendTF, InpADXPeriod, PRICE_CLOSE, MODE_MAIN, 1);
         m_plusDI       = iADX(Symbol(), trendTF, InpADXPeriod, PRICE_CLOSE, MODE_PLUSDI, 1);
         m_minusDI      = iADX(Symbol(), trendTF, InpADXPeriod, PRICE_CLOSE, MODE_MINUSDI, 1);
         m_trendMA      = iMA(Symbol(), trendTF, InpTrendMA_Period, 0, InpTrendMA_Method, PRICE_CLOSE, 1);
         m_trendClose   = iClose(Symbol(), trendTF, 1);
         if(adxVal > 0.0)
           {
            m_adx      = adxVal;
            m_adxValid = true;
           }
         else
           {
            m_adxValid = false;
           }
        }
      return atrChanged;
     }

   double            AtrDistance(const double mult) const
     {
      if(!m_atrValid || mult <= 0.0)
         return 0.0;
      return mult * m_atr;
     }

   bool              RegimeAllowsClassic() const
     {
      if(!InpUseADXRegime || !m_adxValid)
         return true;
      return (m_adx < InpADXThreshold);
     }

   bool              RegimeAllowsPendulum() const
     {
      if(!InpUseADXRegime || !m_adxValid)
         return true;
      return (m_adx >= InpADXThreshold);
     }

   bool              RegimeAllowsBook(const int book) const
     {
      return (book == BOOK_PENDULUM) ? RegimeAllowsPendulum() : RegimeAllowsClassic();
     }

   bool              IsTrendAligned(const int cmd) const
     {
      if(m_trendMA <= 0.0 || m_trendClose <= 0.0)
         return false;
      bool maOk = (cmd == OP_BUY) ? (m_trendClose > m_trendMA) : (m_trendClose < m_trendMA);
      if(!InpADXUseDI)
         return maOk;
      if(m_plusDI <= 0.0 || m_minusDI <= 0.0)
         return maOk;
      bool diOk = (cmd == OP_BUY) ? (m_plusDI > m_minusDI) : (m_minusDI > m_plusDI);
      return (maOk && diOk);
     }

   bool              IsWithinTradingHours() const
     {
      if(InpStartTrade == InpEndTrade)
         return true;
      int hour = TimeHour(TimeCurrent());
      if(InpStartTrade < InpEndTrade)
         return (hour >= InpStartTrade && hour < InpEndTrade);
      return (hour >= InpStartTrade || hour < InpEndTrade);
     }

   bool              IsQuietHour() const
     {
      if(!InpUseQuietHours || InpQuietStartHour == InpQuietEndHour)
         return false;
      int hour = TimeHour(TimeCurrent());
      if(InpQuietStartHour < InpQuietEndHour)
         return (hour >= InpQuietStartHour && hour < InpQuietEndHour);
      return (hour >= InpQuietStartHour || hour < InpQuietEndHour);
     }

   double            CurrentSpreadPoints() const
     {
      if(Point <= 0.0)
         return 0.0;
      return (Ask - Bid) / Point;
     }

   bool              SpreadAcceptable() const
     {
      double spread = CurrentSpreadPoints();
      if(InpMaxSpreadPoints > 0.0 && spread > InpMaxSpreadPoints)
         return false;
      if(InpUseSpreadATRCap && m_atrValid && InpMaxSpreadATR > 0.0 && Point > 0.0)
        {
         double atrPoints = m_atr / Point;
         if(atrPoints > 0.0 && spread > (InpMaxSpreadATR * atrPoints))
            return false;
        }
      return true;
     }

   double            NormalizePrice(const double price) const
     {
      return (price <= 0.0) ? 0.0 : NormalizeDouble(price, Digits);
     }

   static int        LotDigits(const double lotStep)
     {
      if(lotStep >= 1.0)
         return 0;
      if(lotStep >= 0.1)
         return 1;
      if(lotStep >= 0.01)
         return 2;
      return 3;
     }

   double            NormalizeLot(const double rawLot, const bool roundNearest) const
     {
      if(rawLot <= 0.0)
         return 0.0;
      double step = MarketInfo(Symbol(), MODE_LOTSTEP);
      if(step <= 0.0)
         step = 0.01;
      int    digits = LotDigits(step);
      double steps  = roundNearest ? MathRound(rawLot / step) : MathFloor(rawLot / step + 1e-9);
      double result = NormalizeDouble(steps * step, digits);

      double minLot = MarketInfo(Symbol(), MODE_MINLOT);
      double maxLot = MarketInfo(Symbol(), MODE_MAXLOT);
      if(maxLot > 0.0 && result > maxLot)
         result = NormalizeDouble(maxLot, digits);
      if(result < minLot - LOT_EPSILON)
         return 0.0;
      return result;
     }

   // Deposit-currency notional using TickValue / TickSize (accurate for USDJPY, Crosses, XAUUSD, CFDs)
   double            OrderNotionalDeposit(const double lots, const double price) const
     {
      if(lots <= 0.0 || price <= 0.0)
         return 0.0;
      double tickValue = MarketInfo(Symbol(), MODE_TICKVALUE);
      double tickSize  = MarketInfo(Symbol(), MODE_TICKSIZE);
      if(tickValue > 0.0 && tickSize > 0.0)
         return lots * price * (tickValue / tickSize);

      // Fallback only if broker has not populated tickValue before first quote
      double contractSize = MarketInfo(Symbol(), MODE_LOTSIZE);
      if(contractSize <= 0.0)
         contractSize = 100000.0;
      return lots * contractSize;
     }

   double            StopLevelDistance() const
     {
      return MarketInfo(Symbol(), MODE_STOPLEVEL) * Point;
     }

   double            FreezeLevelDistance() const
     {
      return MarketInfo(Symbol(), MODE_FREEZELEVEL) * Point;
     }

   bool              IsOrderFrozen(const int type, const double currentSL, const double currentTP) const
     {
      double freezeDist = FreezeLevelDistance();
      if(freezeDist <= 0.0)
         return false;
      if(type == OP_BUY)
        {
         if(currentSL > 0.0 && MathAbs(Bid - currentSL) <= freezeDist)
            return true;
         if(currentTP > 0.0 && MathAbs(currentTP - Bid) <= freezeDist)
            return true;
        }
      else
         if(type == OP_SELL)
           {
            if(currentSL > 0.0 && MathAbs(currentSL - Ask) <= freezeDist)
               return true;
            if(currentTP > 0.0 && MathAbs(Ask - currentTP) <= freezeDist)
               return true;
           }
      return false;
     }
  };

//====================================================================
// 6. PERSISTENCE & LEASE MANAGER
//====================================================================
#define GV_SCHEMA    "SCH"
#define GV_NEXTLOT   "NXL"
#define GV_BID       "BID"
#define GV_BSTART    "BST"
#define GV_BACTIVE   "BAC"
#define GV_BLEVEL    "BLV"
#define GV_SSTART    "SST"
#define GV_SBASE     "SBS"
#define GV_SPEAK     "SPK"
#define GV_LASTCMD   "CMD"
#define GV_LASTDIR   "LDR"
#define GV_EQSTOP    "EQS"
#define GV_EQTIME    "EQT"
#define GV_EQWHY     "EQW"

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
class CPersistenceManager
  {
private:
   string            m_prefix[BOOK_COUNT];
   string            m_ownerGV[BOOK_COUNT];
   string            m_beatGV[BOOK_COUNT];
   string            m_versionGV;
   string            m_sharedDirGV;
   int               m_ownerToken;
   bool              m_lockOwned;
   bool              m_leaseLost;
   datetime          m_lastTouch;

   // Tester-isolated in-memory store
   string            m_memKeys[];
   double            m_memVals[];

   int               FindMemKey(const string key) const
     {
      int n = ArraySize(m_memKeys);
      for(int i = 0; i < n; i++)
         if(m_memKeys[i] == key)
            return i;
      return -1;
     }

public:
                     CPersistenceManager()
     {
      m_versionGV   = "";
      m_sharedDirGV = "";
      m_ownerToken  = 0;
      m_lockOwned   = false;
      m_leaseLost   = false;
      m_lastTouch   = 0;
     }

   bool              IsLeaseLost() const { return m_leaseLost; }

   bool              HasKey(const string fullKey) const
     {
      if(IsTesting())
         return (FindMemKey(fullKey) >= 0);
      return GlobalVariableCheck(fullKey);
     }

   double            GetVal(const string fullKey, const double fallback = 0.0) const
     {
      if(IsTesting())
        {
         int idx = FindMemKey(fullKey);
         return (idx >= 0) ? m_memVals[idx] : fallback;
        }
      if(!GlobalVariableCheck(fullKey))
         return fallback;
      return GlobalVariableGet(fullKey);
     }

   void              SetVal(const string fullKey, const double val)
     {
      if(IsTesting())
        {
         int idx = FindMemKey(fullKey);
         if(idx < 0)
           {
            idx = ArraySize(m_memKeys);
            ArrayResize(m_memKeys, idx + 1);
            ArrayResize(m_memVals, idx + 1);
            m_memKeys[idx] = fullKey;
           }
         m_memVals[idx] = val;
         return;
        }
      GlobalVariableSet(fullKey, val);
     }

   void              DelKey(const string fullKey)
     {
      if(IsTesting())
        {
         int idx = FindMemKey(fullKey);
         if(idx >= 0)
           {
            int last = ArraySize(m_memKeys) - 1;
            if(idx < last)
              {
               m_memKeys[idx] = m_memKeys[last];
               m_memVals[idx] = m_memVals[last];
              }
            ArrayResize(m_memKeys, last);
            ArrayResize(m_memVals, last);
           }
         return;
        }
      if(GlobalVariableCheck(fullKey))
         GlobalVariableDel(fullKey);
     }

   void              Flush()
     {
      if(!IsTesting())
         GlobalVariablesFlush();
     }

   string            BookKey(const int book, const string shortKey) const
     {
      return m_prefix[book] + shortKey;
     }

   void              EnsureBookKey(const int book, const string shortKey, const double defaultVal)
     {
      string k = BookKey(book, shortKey);
      if(!HasKey(k))
         SetVal(k, defaultVal);
     }

   static void       ResolveMagics(int &classicMagic, int &pendulumMagic)
     {
      if(InpMagicNumber > 0)
        {
         int clamped = InpMagicNumber;
         if(clamped > 2147483000)
            clamped = (clamped % 1000000000) + 1000;
         classicMagic  = clamped;
         pendulumMagic = clamped + 1;
         return;
        }
      string seed = IntegerToString(AccountNumber()) + "|" +
                    AccountServer() + "|" +
                    Symbol() + "|" +
                    IntegerToString(Period());
      int h = (CHokkyUtil::PositiveHash(seed) % 90000000) + 10000000;
      classicMagic  = h * 10 + 1;
      pendulumMagic = h * 10 + 2;
     }

   void              InitNamespaces(const int classicMagic, const int pendulumMagic, const int ownerToken)
     {
      m_ownerToken = ownerToken;
      string scopeSeed = IntegerToString(AccountNumber()) + "|" + AccountServer() + "|" + Symbol();
      string scopeHash = IntegerToString(CHokkyUtil::PositiveHash(scopeSeed) % 100000000);

      int magics[BOOK_COUNT];
      magics[BOOK_CLASSIC]  = classicMagic;
      magics[BOOK_PENDULUM] = pendulumMagic;

      for(int b = 0; b < BOOK_COUNT; b++)
        {
         string root   = HOKKY_GV_ROOT + scopeHash + "_" + IntegerToString(magics[b]) + "_";
         m_prefix[b]   = root;
         m_ownerGV[b]  = root + "OWN";
         m_beatGV[b]   = root + "BET";
        }
      m_versionGV   = HOKKY_GV_ROOT + scopeHash + "_" + IntegerToString(classicMagic) + "_VER";
      m_sharedDirGV = HOKKY_GV_ROOT + scopeHash + "_" + IntegerToString(classicMagic) + "_SHD";
     }

   bool              VerifyOrUpdateVersionStamp(const int totalOwnOrders)
     {
      double expected = (double)CHokkyUtil::PositiveHash(InpVersionStamp);
      if(HasKey(m_versionGV))
        {
         double stored = GetVal(m_versionGV, expected);
         if(MathAbs(stored - expected) > 0.5)
           {
            if(totalOwnOrders == 0 || InpPurgeStateOnInit)
              {
               SetVal(m_versionGV, expected);
               Flush();
               return true;
              }
            Print("HOKKY V12: Version stamp mismatch with active orders. Stored=", stored, " Expected=", expected);
            return false;
           }
        }
      else
        {
         SetVal(m_versionGV, expected);
         Flush();
        }
      return true;
     }

   bool              AcquireLeases()
     {
      if(IsTesting())
        {
         m_lockOwned = true;
         return true;
        }
      datetime now = TimeLocal();
      for(int b = 0; b < BOOK_COUNT; b++)
        {
         if(!GlobalVariableCheck(m_ownerGV[b]))
            GlobalVariableSet(m_ownerGV[b], 0.0);
         if(!GlobalVariableCheck(m_beatGV[b]))
            GlobalVariableSet(m_beatGV[b], 0.0);

         double   observed = GlobalVariableGet(m_ownerGV[b]);
         datetime beat     = (datetime)GlobalVariableGet(m_beatGV[b]);
         if(observed != 0.0 && (now - beat) < InpLeaseStaleSeconds)
           {
            for(int r = 0; r < b; r++)
               ReleaseBookLease(r);
            return false;
           }
         if(!GlobalVariableSetOnCondition(m_ownerGV[b], (double)m_ownerToken, observed))
           {
            for(int r2 = 0; r2 < b; r2++)
               ReleaseBookLease(r2);
            return false;
           }
         GlobalVariableSet(m_beatGV[b], (double)now);
        }
      GlobalVariablesFlush();
      m_lockOwned = true;
      m_leaseLost = false;
      return true;
     }

   void              ReleaseBookLease(const int book)
     {
      if(IsTesting())
         return;
      if(GlobalVariableCheck(m_ownerGV[book]) && (int)GlobalVariableGet(m_ownerGV[book]) == m_ownerToken)
        {
         GlobalVariableSet(m_beatGV[book], 0.0);
         GlobalVariableSet(m_ownerGV[book], 0.0);
        }
     }

   void              ReleaseAllLeases()
     {
      if(!m_lockOwned)
         return;
      for(int b = 0; b < BOOK_COUNT; b++)
         ReleaseBookLease(b);
      Flush();
      m_lockOwned = false;
     }

   bool              UpdateHeartbeat()
     {
      if(IsTesting() || !m_lockOwned)
         return !m_leaseLost;
      datetime now = TimeLocal();
      for(int b = 0; b < BOOK_COUNT; b++)
        {
         if((int)GlobalVariableGet(m_ownerGV[b]) != m_ownerToken)
           {
            m_lockOwned = false;
            m_leaseLost = true;
            Alert("HOKKY V12: Instance lease lost on ", Symbol());
            return false;
           }
         GlobalVariableSet(m_beatGV[b], (double)now);
        }
      return true;
     }

   void              TouchVariables()
     {
      if(IsTesting())
         return;
      if((TimeCurrent() - m_lastTouch) < HEARTBEAT_TOUCH_SEC)
         return;
      m_lastTouch = TimeCurrent();
      int total = GlobalVariablesTotal();
      for(int i = 0; i < total; i++)
        {
         string name = GlobalVariableName(i);
         for(int b = 0; b < BOOK_COUNT; b++)
           {
            if(StringFind(name, m_prefix[b]) == 0)
               GlobalVariableSet(name, GlobalVariableGet(name));
           }
        }
     }

   void              PurgeBookState(const int book)
     {
      string keys[14] =
        {
         GV_SCHEMA, GV_NEXTLOT, GV_BID, GV_BSTART, GV_BACTIVE, GV_BLEVEL,
         GV_SSTART, GV_SBASE, GV_SPEAK, GV_LASTCMD, GV_LASTDIR,
         GV_EQSTOP, GV_EQTIME, GV_EQWHY
        };
      for(int i = 0; i < 14; i++)
         DelKey(BookKey(book, keys[i]));
      Flush();
     }

   void              PurgeSharedDir()
     {
      DelKey(m_sharedDirGV);
      Flush();
     }

   int               GetSharedLastDir() const
     {
      if(!HasKey(m_sharedDirGV))
         return DIR_NONE;
      int d = (int)GetVal(m_sharedDirGV, DIR_NONE);
      return (d == OP_BUY || d == OP_SELL) ? d : DIR_NONE;
     }

   void              SetSharedLastDir(const int dir)
     {
      if(dir == OP_BUY || dir == OP_SELL)
        {
         SetVal(m_sharedDirGV, (double)dir);
         Flush();
        }
     }
  };

//====================================================================
// 7. SAFE BROKER TRADE EXECUTOR
//====================================================================
class CTradeExecutor
  {
private:
   CMarketContext    *m_market;
   CHokkyLogger      *m_logger;

public:
                     CTradeExecutor()
     {
      m_market = NULL;
      m_logger = NULL;
     }

   void              Init(CMarketContext *market, CHokkyLogger *logger)
     {
      m_market = market;
      m_logger = logger;
     }

   bool              IsTradeContextUsable() const
     {
      if(IsTesting())
         return IsTradeAllowed();
      return (IsTradeAllowed() && !IsTradeContextBusy());
     }

   bool              MatchesBookOrder(const int book, const int magic) const
     {
      if(OrderSymbol() != Symbol())
         return false;
      if(OrderMagicNumber() == magic)
         return true;
      if(!InpStrictMagicMatch)
        {
         string prefix = (book == BOOK_PENDULUM) ? "P|B" : "C|B";
         if(StringFind(OrderComment(), prefix) == 0)
            return true;
        }
      return false;
     }

   void              ConformNewOrderStops(const int cmd, const double entryPrice, double &sl, double &tp) const
     {
      double minDist = MathMax(m_market.StopLevelDistance(), m_market.FreezeLevelDistance()) + Point;
      if(cmd == OP_BUY)
        {
         if(sl > 0.0 && (Bid - sl) < minDist)
            sl = Bid - minDist;
         if(tp > 0.0)
           {
            double minBuyTP = MathMax(Ask + Point, Bid + minDist);
            if(tp < minBuyTP)
               tp = minBuyTP;
           }
        }
      else
         if(cmd == OP_SELL)
           {
            if(sl > 0.0 && (sl - Ask) < minDist)
               sl = Ask + minDist;
            if(tp > 0.0)
              {
               double maxSellTP = MathMin(Bid - Point, Ask - minDist);
               if(tp > maxSellTP)
                  tp = maxSellTP;
              }
           }
      sl = m_market.NormalizePrice(sl);
      tp = m_market.NormalizePrice(tp);
     }

   bool              CanModifyStopsSafely(const int cmd, double &sl, double &tp) const
     {
      double minDist = MathMax(m_market.StopLevelDistance(), m_market.FreezeLevelDistance()) + Point;
      if(cmd == OP_BUY)
        {
         if(sl > 0.0 && (Bid - sl) < minDist)
            return false;
         if(tp > 0.0 && (tp - Bid) < minDist)
            return false;
        }
      else
         if(cmd == OP_SELL)
           {
            if(sl > 0.0 && (sl - Ask) < minDist)
               return false;
            if(tp > 0.0 && (Ask - tp) < minDist)
               return false;
           }
      sl = m_market.NormalizePrice(sl);
      tp = m_market.NormalizePrice(tp);
      return true;
     }

   int               SendMarketAttempt(const int magic, const int cmd, const double lot,
                                       const double sl, const double tp, const string comment)
     {
      for(int attempt = 0; attempt < MAX_SEND_ATTEMPTS; attempt++)
        {
         if(!IsTradeContextUsable())
            return -1;
         RefreshRates();
         double price = (cmd == OP_BUY) ? Ask : Bid;
         double useSL = sl;
         double useTP = tp;
         ConformNewOrderStops(cmd, price, useSL, useTP);

         ResetLastError();
         int ticket = OrderSend(Symbol(), cmd, lot, price, InpSlippage,
                                useSL, useTP, comment, magic, 0,
                                (cmd == OP_BUY) ? clrDodgerBlue : clrTomato);
         if(ticket > 0)
            return ticket;

         int err = GetLastError();
         if(err == ERR_INVALID_STOPS)
            return -2;
         if(!CHokkyUtil::IsTransientTradeError(err))
            return -1;
         if(!IsTesting() && attempt < MAX_SEND_ATTEMPTS - 1)
            Sleep(50 + attempt * 50);
        }
      return -1;
     }

   bool              SafeOrderModify(const int book, const int magic, const int ticket,
                                     const double requestedSL, const double requestedTP,
                                     const bool neverLoosenSL)
     {
      for(int attempt = 0; attempt < MAX_CLOSE_ATTEMPTS; attempt++)
        {
         if(!OrderSelect(ticket, SELECT_BY_TICKET) || OrderCloseTime() > 0 || !IsTradeContextUsable())
            return false;
         if(!MatchesBookOrder(book, magic))
            return false;

         RefreshRates();
         int    cmd   = OrderType();
         double curSL = OrderStopLoss();
         double curTP = OrderTakeProfit();

         if(m_market.IsOrderFrozen(cmd, curSL, curTP))
            return false;

         double sl = requestedSL;
         double tp = requestedTP;

         // Enforce monotonic SL protection when trailing or repairing
         if(neverLoosenSL && curSL > 0.0 && sl > 0.0)
           {
            if(cmd == OP_BUY  && sl < curSL - Point * 0.5)
               sl = curSL;
            if(cmd == OP_SELL && sl > curSL + Point * 0.5)
               sl = curSL;
           }

         if(!CanModifyStopsSafely(cmd, sl, tp))
            return false;

         double minStep = (curSL > 0.0 && curTP > 0.0)
                          ? MathMax(InpMinModifyPoints * Point, Point * 0.5)
                          : (Point * 0.5);
         if(MathAbs(sl - curSL) < minStep && MathAbs(tp - curTP) < minStep)
            return true;

         ResetLastError();
         if(OrderModify(ticket, OrderOpenPrice(), sl, tp, 0, clrNONE))
            return true;

         int err = GetLastError();
         if(err == ERR_NO_RESULT)
            return true;
         if(!CHokkyUtil::IsTransientTradeError(err))
            return false;
         if(!IsTesting() && attempt < MAX_CLOSE_ATTEMPTS - 1)
            Sleep(50 + attempt * 50);
        }
      return false;
     }

   bool              SafeOrderClose(const int book, const int magic, const int ticket,
                                    const double requestedLots, const string reasonTag)
     {
      for(int attempt = 0; attempt < MAX_CLOSE_ATTEMPTS; attempt++)
        {
         if(!OrderSelect(ticket, SELECT_BY_TICKET) || OrderCloseTime() > 0 || !IsTradeContextUsable())
            return false;
         if(!MatchesBookOrder(book, magic))
            return false;

         RefreshRates();
         int    cmd = OrderType();
         if(m_market.IsOrderFrozen(cmd, OrderStopLoss(), OrderTakeProfit()))
            return false;

         double vol = requestedLots;
         if(vol <= 0.0 || vol > OrderLots() + LOT_EPSILON)
            vol = OrderLots();
         if(vol <= 0.0)
            return false;

         double price = (cmd == OP_BUY) ? Bid : Ask;
         ResetLastError();
         if(OrderClose(ticket, vol, price, InpExitSlippage, clrYellow))
           {
            m_logger.LogTrade(book, magic, "CLOSE", ticket, vol, price, 0.0, 0.0, reasonTag);
            return true;
           }
         int err = GetLastError();
         if(!CHokkyUtil::IsTransientTradeError(err))
            return false;
         if(!IsTesting() && attempt < MAX_CLOSE_ATTEMPTS - 1)
            Sleep(50 + attempt * 50);
        }
      return false;
     }

   // Institutional spread-saving opposite position netting for full basket unwinds
   bool              TryCloseHedgedPair(const int book, const int magic, const int buyTicket, const int sellTicket)
     {
      if(!InpUseOrderCloseBy || buyTicket <= 0 || sellTicket <= 0 || !IsTradeContextUsable())
         return false;
      if(!OrderSelect(buyTicket, SELECT_BY_TICKET) || OrderCloseTime() > 0 || !MatchesBookOrder(book, magic))
         return false;
      double buyLots = OrderLots();
      if(!OrderSelect(sellTicket, SELECT_BY_TICKET) || OrderCloseTime() > 0 || !MatchesBookOrder(book, magic))
         return false;
      double matchedLots = MathMin(buyLots, OrderLots());

      ResetLastError();
      if(OrderCloseBy(buyTicket, sellTicket, clrAqua))
        {
         m_logger.LogTrade(book, magic, "CLOSE-BY", buyTicket, matchedLots, Bid, 0.0, 0.0,
                           "paired with #" + IntegerToString(sellTicket));
         return true;
        }
      return false;
     }
  };

//====================================================================
// 8. SINGLE-BOOK ENGINE (ENCAPSULATED STATE MACHINE + CACHE + STRATEGY)
//====================================================================
class CBookEngine
  {
private:
   int                  m_bookId;
   bool                 m_enabled;
   int                  m_magic;
   ENUM_EA_STATE        m_state;
   string               m_stateReason;

   CMarketContext      *m_market;
   CPersistenceManager *m_persist;
   CTradeExecutor      *m_exec;
   CHokkyLogger        *m_logger;

   // Cached open orders for this book
   SOrderRecord         m_buys[];
   SOrderRecord         m_sells[];
   int                  m_buyCount;
   int                  m_sellCount;
   double               m_buyLots;
   double               m_sellLots;
   double               m_buyAvg;
   double               m_sellAvg;
   double               m_buyPL;
   double               m_sellPL;
   double               m_floatingPL;
   double               m_notional;

   datetime             m_buyNewestTime;
   datetime             m_sellNewestTime;
   double               m_buyNewestPrice;
   double               m_sellNewestPrice;
   int                  m_buyNewestTicket;
   int                  m_sellNewestTicket;
   int                  m_maxOpenLevel;

   bool                 m_cacheDirty;
   datetime             m_lastCacheRefresh;

   // Basket & Session Lifecycle
   int                  m_basketId;
   datetime             m_basketStart;
   bool                 m_basketActive;
   double               m_basketRealized;
   double               m_nextRecoveryLot;
   int                  m_activeBasketLevel;
   int                  m_previousOpenCount;
   int                  m_initialTradesCount;
   int                  m_lastInitDirection;

   datetime             m_sessionStart;
   double               m_sessionBaseBalance;
   double               m_sessionRealized;
   double               m_sessionPeakNet;
   double               m_sessionDDPct;

   // Deterministic History Tracking
   int                  m_lastHistoryTotal;
   datetime             m_lastHistoryScan;
   datetime             m_lastCloseLogWatermark;
   int                  m_recentLoggedTickets[RECENT_CLOSE_RING_SIZE];
   int                  m_recentLoggedIdx;

   // Execution & Protection State
   datetime             m_lastBarTime;
   bool                 m_protectionDirty;
   datetime             m_nextRepairTime;
   int                  m_closeFailStreak;
   datetime             m_lastHedgeOffset;
   double               m_postHarvestPrice;
   int                  m_postHarvestClosedSide;
   bool                 m_nettingDetected;

   // Async Close FSM State
   ENUM_CLOSE_MODE      m_pendingMode;
   int                  m_pendingSide;
   string               m_pendingReason;
   bool                 m_pendingLatchAfter;
   datetime             m_pendingStartTime;

   bool              WasCloseLoggedRecently(const int ticket) const
     {
      for(int i = 0; i < RECENT_CLOSE_RING_SIZE; i++)
         if(m_recentLoggedTickets[i] == ticket)
            return true;
      return false;
     }

   void              RecordCloseLogged(const int ticket)
     {
      m_recentLoggedTickets[m_recentLoggedIdx] = ticket;
      m_recentLoggedIdx = (m_recentLoggedIdx + 1) % RECENT_CLOSE_RING_SIZE;
     }

   string            InferBrokerCloseReason() const
     {
      double cp   = OrderClosePrice();
      double sl   = OrderStopLoss();
      double tp   = OrderTakeProfit();
      int    type = OrderType();
      if(sl > 0.0)
        {
         if((type == OP_BUY  && cp <= sl + Point * 3.0) ||
            (type == OP_SELL && cp >= sl - Point * 3.0))
            return "SL";
        }
      if(tp > 0.0)
        {
         if((type == OP_BUY  && cp >= tp - Point * 3.0) ||
            (type == OP_SELL && cp <= tp + Point * 3.0))
            return "TP";
        }
      return "external/manual";
     }

public:
                     CBookEngine()
     {
      m_bookId                = BOOK_CLASSIC;
      m_enabled               = false;
      m_magic                 = 0;
      m_state                 = EA_STARTING;
      m_stateReason           = "starting";
      m_market                = NULL;
      m_persist               = NULL;
      m_exec                  = NULL;
      m_logger                = NULL;
      m_buyCount              = 0;
      m_sellCount             = 0;
      m_buyLots               = 0.0;
      m_sellLots              = 0.0;
      m_buyAvg                = 0.0;
      m_sellAvg               = 0.0;
      m_buyPL                 = 0.0;
      m_sellPL                = 0.0;
      m_floatingPL            = 0.0;
      m_notional              = 0.0;
      m_buyNewestTime         = 0;
      m_sellNewestTime        = 0;
      m_buyNewestPrice        = 0.0;
      m_sellNewestPrice       = 0.0;
      m_buyNewestTicket       = 0;
      m_sellNewestTicket      = 0;
      m_maxOpenLevel          = -1;
      m_cacheDirty            = true;
      m_lastCacheRefresh      = 0;
      m_basketId              = 0;
      m_basketStart           = 0;
      m_basketActive          = false;
      m_basketRealized        = 0.0;
      m_nextRecoveryLot       = 0.01;
      m_activeBasketLevel     = 0;
      m_previousOpenCount     = 0;
      m_initialTradesCount    = 0;
      m_lastInitDirection     = DIR_NONE;
      m_sessionStart          = 0;
      m_sessionBaseBalance    = 0.0;
      m_sessionRealized       = 0.0;
      m_sessionPeakNet        = 0.0;
      m_sessionDDPct          = 0.0;
      m_lastHistoryTotal      = -1;
      m_lastHistoryScan       = 0;
      m_lastCloseLogWatermark = 0;
      m_recentLoggedIdx       = 0;
      m_lastBarTime           = 0;
      m_protectionDirty       = true;
      m_nextRepairTime        = 0;
      m_closeFailStreak       = 0;
      m_lastHedgeOffset       = 0;
      m_postHarvestPrice      = 0.0;
      m_postHarvestClosedSide = -1;
      m_nettingDetected       = false;
      m_pendingMode           = CLOSE_NONE;
      m_pendingSide           = -1;
      m_pendingReason         = "";
      m_pendingLatchAfter     = false;
      m_pendingStartTime      = 0;
      for(int i = 0; i < RECENT_CLOSE_RING_SIZE; i++)
         m_recentLoggedTickets[i] = 0;
     }

   // --- Read Accessors ---
   int               GetBookId()            const { return m_bookId; }
   bool              IsEnabled()            const { return m_enabled; }
   void              SetEnabled(const bool flag)  { m_enabled = flag; }
   int               GetMagic()             const { return m_magic; }
   ENUM_EA_STATE     GetState()             const { return m_state; }
   string            GetStateReason()       const { return m_stateReason; }
   void              SetState(const ENUM_EA_STATE s, const string r) { m_state = s; m_stateReason = r; }

   int               GetBuyCount()          const { return m_buyCount; }
   int               GetSellCount()         const { return m_sellCount; }
   int               CountOwnOrders()       const { return m_buyCount + m_sellCount; }
   double            GetBuyLots()           const { return m_buyLots; }
   double            GetSellLots()          const { return m_sellLots; }
   double            GetTotalLots()         const { return m_buyLots + m_sellLots; }
   double            GetFloatingPL()        const { return m_floatingPL; }
   double            GetNotional()          const { return m_notional; }
   int               GetActiveLevel()       const { return m_activeBasketLevel; }
   int               GetBasketId()          const { return m_basketId; }
   bool              IsBasketActive()       const { return m_basketActive; }
   double            GetSessionDDPct()      const { return m_sessionDDPct; }
   int               GetCloseFailStreak()   const { return m_closeFailStreak; }
   bool              IsNettingDetected()    const { return m_nettingDetected; }
   ENUM_CLOSE_MODE   GetPendingMode()     const { return m_pendingMode; }
   void              MarkProtectionDirty()        { m_protectionDirty = true; }
   void              MarkCacheDirty()             { m_cacheDirty = true; }

   // --- Book Parameter Resolution ---
   double            BaseLots() const
     {
      double v = (m_bookId == BOOK_PENDULUM) ? InpPendulumLots : InpClassicLots;
      return (v > 0.0) ? v : InpLots;
     }

   int               MaxLevel() const
     {
      int v = (m_bookId == BOOK_PENDULUM) ? InpPendulumMaxLevel : InpClassicMaxLevel;
      return (v > 0) ? v : InpMaxLevel;
     }

   double            MaxOrderLot() const
     {
      double v = (m_bookId == BOOK_PENDULUM) ? InpPendulumMaxOrderLot : InpClassicMaxOrderLot;
      return (v > 0.0) ? v : InpMaxOrderLot;
     }

   double            PerOrderCap() const
     {
      return (InpDbLots == LOT_RECOVERY) ? InpMaxRecoveryLot : MaxOrderLot();
     }

   string            BuildOrderComment(const int level) const
     {
      return CHokkyUtil::BookPrefix(m_bookId) +
             "|B" + IntegerToString(m_basketId) +
             "|L" + IntegerToString(level);
     }

   void              Setup(const int bookId, const bool enabled, const int magic,
                           CMarketContext *market, CPersistenceManager *persist,
                           CTradeExecutor *exec, CHokkyLogger *logger)
     {
      m_bookId              = bookId;
      m_enabled             = enabled;
      m_magic               = magic;
      m_market              = market;
      m_persist             = persist;
      m_exec                = exec;
      m_logger              = logger;
      m_lastCloseLogWatermark = TimeCurrent();
     }

   // --- Persistent State Lifecycle ---
   void              LoadState()
     {
      string schemaKey = m_persist.BookKey(m_bookId, GV_SCHEMA);
      if(m_persist.HasKey(schemaKey))
        {
         double oldSchema = m_persist.GetVal(schemaKey, 0.0);
         if(oldSchema > 0.0 && oldSchema < HOKKY_STATE_SCHEMA && CountOwnOrders() == 0)
            m_persist.PurgeBookState(m_bookId);
        }

      m_persist.EnsureBookKey(m_bookId, GV_SCHEMA,  HOKKY_STATE_SCHEMA);
      m_persist.EnsureBookKey(m_bookId, GV_NEXTLOT, BaseLots());
      m_persist.EnsureBookKey(m_bookId, GV_BID,     0.0);
      m_persist.EnsureBookKey(m_bookId, GV_BSTART,  0.0);
      m_persist.EnsureBookKey(m_bookId, GV_BACTIVE, 0.0);
      m_persist.EnsureBookKey(m_bookId, GV_BLEVEL,  0.0);
      m_persist.EnsureBookKey(m_bookId, GV_SSTART, (double)TimeCurrent());
      m_persist.EnsureBookKey(m_bookId, GV_SBASE,   AccountBalance());
      m_persist.EnsureBookKey(m_bookId, GV_SPEAK,   0.0);
      m_persist.EnsureBookKey(m_bookId, GV_LASTCMD, 0.0);
      m_persist.EnsureBookKey(m_bookId, GV_LASTDIR, (double)DIR_NONE);

      m_lastInitDirection  = (int)m_persist.GetVal(m_persist.BookKey(m_bookId, GV_LASTDIR), DIR_NONE);
      m_nextRecoveryLot    = m_persist.GetVal(m_persist.BookKey(m_bookId, GV_NEXTLOT), BaseLots());
      if(m_nextRecoveryLot <= 0.0)
         m_nextRecoveryLot = BaseLots();

      m_basketId           = (int)m_persist.GetVal(m_persist.BookKey(m_bookId, GV_BID), 0.0);
      m_basketStart        = (datetime)m_persist.GetVal(m_persist.BookKey(m_bookId, GV_BSTART), 0.0);
      m_basketActive       = (m_persist.GetVal(m_persist.BookKey(m_bookId, GV_BACTIVE), 0.0) > 0.5);
      m_activeBasketLevel  = (int)m_persist.GetVal(m_persist.BookKey(m_bookId, GV_BLEVEL), 0.0);
      m_sessionStart       = (datetime)m_persist.GetVal(m_persist.BookKey(m_bookId, GV_SSTART), (double)TimeCurrent());
      m_sessionBaseBalance = m_persist.GetVal(m_persist.BookKey(m_bookId, GV_SBASE), AccountBalance());
      m_sessionPeakNet     = m_persist.GetVal(m_persist.BookKey(m_bookId, GV_SPEAK), 0.0);

      if(m_sessionStart <= 0)
         m_sessionStart = TimeCurrent();
      if(m_sessionBaseBalance <= 0.0)
         m_sessionBaseBalance = MathMax(AccountBalance(), 1.0);
     }

   void              SaveBasketState()
     {
      m_persist.SetVal(m_persist.BookKey(m_bookId, GV_BID), (double)m_basketId);
      m_persist.SetVal(m_persist.BookKey(m_bookId, GV_BSTART), (double)m_basketStart);
      m_persist.SetVal(m_persist.BookKey(m_bookId, GV_BACTIVE), m_basketActive ? 1.0 : 0.0);
      m_persist.SetVal(m_persist.BookKey(m_bookId, GV_BLEVEL), (double)m_activeBasketLevel);
      m_persist.Flush();
     }

   void              ResetSessionState()
     {
      m_sessionStart       = TimeCurrent();
      m_sessionBaseBalance = MathMax(AccountBalance(), 1.0);
      m_sessionRealized    = 0.0;
      m_sessionPeakNet     = 0.0;
      m_sessionDDPct       = 0.0;
      m_initialTradesCount = 0;

      m_persist.SetVal(m_persist.BookKey(m_bookId, GV_SSTART), (double)m_sessionStart);
      m_persist.SetVal(m_persist.BookKey(m_bookId, GV_SBASE),  m_sessionBaseBalance);
      m_persist.SetVal(m_persist.BookKey(m_bookId, GV_SPEAK),  0.0);
      m_lastHistoryTotal = -1;
     }

   bool              ApplyStateCommand()
     {
      if(InpStateCommand == STATE_KEEP || InpStateCommandId <= 0)
         return true;
      int lastCmd = (int)m_persist.GetVal(m_persist.BookKey(m_bookId, GV_LASTCMD), 0.0);
      if(lastCmd == InpStateCommandId)
         return true;
      if(CountOwnOrders() > 0)
        {
         Print("HOKKY V12: State command refused - ", CHokkyUtil::BookName(m_bookId), " has open orders.");
         return false;
        }
      if(InpStateCommand == STATE_RESET_DD_LATCH || InpStateCommand == STATE_RESET_ALL_RISK)
        {
         m_persist.DelKey(m_persist.BookKey(m_bookId, GV_EQSTOP));
         m_persist.DelKey(m_persist.BookKey(m_bookId, GV_EQTIME));
         m_persist.DelKey(m_persist.BookKey(m_bookId, GV_EQWHY));
        }
      if(InpStateCommand == STATE_RESET_RECOVERY || InpStateCommand == STATE_RESET_ALL_RISK)
         m_persist.SetVal(m_persist.BookKey(m_bookId, GV_NEXTLOT), BaseLots());
      if(InpStateCommand == STATE_RESET_SESSION || InpStateCommand == STATE_RESET_ALL_RISK)
         ResetSessionState();
      if(InpStateCommand == STATE_RESET_ALL_RISK)
        {
         m_persist.SetVal(m_persist.BookKey(m_bookId, GV_LASTDIR), (double)DIR_NONE);
         m_lastInitDirection = DIR_NONE;
         m_persist.PurgeSharedDir();
        }
      m_persist.SetVal(m_persist.BookKey(m_bookId, GV_LASTCMD), (double)InpStateCommandId);
      m_persist.Flush();
      LoadState();
      return true;
     }

   bool              IsEquityStopLatched() const
     {
      return (m_persist.GetVal(m_persist.BookKey(m_bookId, GV_EQSTOP), 0.0) > 0.5);
     }

   void              LatchEquityStop(const string reason)
     {
      m_persist.SetVal(m_persist.BookKey(m_bookId, GV_EQSTOP), 1.0);
      m_persist.SetVal(m_persist.BookKey(m_bookId, GV_EQTIME), (double)TimeCurrent());
      m_persist.SetVal(m_persist.BookKey(m_bookId, GV_EQWHY), (double)CHokkyUtil::PositiveHash(reason));
      m_persist.Flush();
      m_state       = EA_DD_LATCHED;
      m_stateReason = reason;
      m_logger.LogTrade(m_bookId, m_magic, "RISK-LATCH", 0, 0.0, 0.0, 0.0, 0.0, reason);
      Alert("HOKKY V12 RISK STOP LATCHED [", CHokkyUtil::BookName(m_bookId), "]: ", reason);
     }

   void              CheckLatchRelease()
     {
      if(!IsEquityStopLatched())
         return;
      if(InpDDResetMode != EQRESET_COOLDOWN || InpDDCooldownMin <= 0)
         return;
      datetime latchedAt = (datetime)m_persist.GetVal(m_persist.BookKey(m_bookId, GV_EQTIME), 0.0);
      if((TimeCurrent() - latchedAt) < (InpDDCooldownMin * 60))
         return;

      m_persist.DelKey(m_persist.BookKey(m_bookId, GV_EQSTOP));
      m_persist.DelKey(m_persist.BookKey(m_bookId, GV_EQTIME));
      m_persist.DelKey(m_persist.BookKey(m_bookId, GV_EQWHY));
      ResetSessionState();
      m_persist.Flush();

      m_state       = m_market.IsAtrValid() ? EA_RUNNING : EA_WAIT_ATR;
      m_stateReason = "risk cooldown released";
      m_logger.LogTrade(m_bookId, m_magic, "LATCH-RELEASE", 0, 0.0, 0.0, 0.0, 0.0, "cooldown expired");
     }

   // --- Single-Pass Order Cache & Level Reconstruction ---
   void              RefreshCache()
     {
      m_buyCount         = 0;
      m_sellCount        = 0;
      m_buyLots          = 0.0;
      m_sellLots         = 0.0;
      m_buyAvg           = 0.0;
      m_sellAvg          = 0.0;
      m_buyPL            = 0.0;
      m_sellPL           = 0.0;
      m_floatingPL       = 0.0;
      m_notional         = 0.0;
      m_buyNewestTime    = 0;
      m_sellNewestTime   = 0;
      m_buyNewestPrice   = 0.0;
      m_sellNewestPrice  = 0.0;
      m_buyNewestTicket  = 0;
      m_sellNewestTicket = 0;
      m_maxOpenLevel     = -1;

      ArrayResize(m_buys,  0);
      ArrayResize(m_sells, 0);

      double buyPV  = 0.0;
      double sellPV = 0.0;
      int    total  = OrdersTotal();

      for(int i = 0; i < total; i++)
        {
         if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
            continue;
         if(!m_exec.MatchesBookOrder(m_bookId, m_magic))
            continue;
         int type = OrderType();
         if(type != OP_BUY && type != OP_SELL)
            continue;

         SOrderRecord rec;
         rec.ticket    = OrderTicket();
         rec.type      = type;
         rec.openTime  = OrderOpenTime();
         rec.openPrice = OrderOpenPrice();
         rec.lots      = OrderLots();
         rec.currentSL = OrderStopLoss();
         rec.currentTP = OrderTakeProfit();
         rec.level     = CHokkyUtil::ParseLevelFromComment(OrderComment());
         rec.netPL     = OrderProfit() + OrderSwap() + OrderCommission();

         if(rec.level > m_maxOpenLevel)
            m_maxOpenLevel = rec.level;

         m_floatingPL += rec.netPL;
         m_notional   += m_market.OrderNotionalDeposit(rec.lots, rec.openPrice);

         if(type == OP_BUY)
           {
            int idx = m_buyCount++;
            ArrayResize(m_buys, m_buyCount);
            m_buys[idx] = rec;
            m_buyLots  += rec.lots;
            m_buyPL    += rec.netPL;
            buyPV      += rec.openPrice * rec.lots;
            if(CHokkyUtil::IsNewerOrder(rec.openTime, rec.ticket, m_buyNewestTime, m_buyNewestTicket))
              {
               m_buyNewestTime   = rec.openTime;
               m_buyNewestTicket = rec.ticket;
               m_buyNewestPrice  = rec.openPrice;
              }
           }
         else
           {
            int idx = m_sellCount++;
            ArrayResize(m_sells, m_sellCount);
            m_sells[idx] = rec;
            m_sellLots  += rec.lots;
            m_sellPL    += rec.netPL;
            sellPV      += rec.openPrice * rec.lots;
            if(CHokkyUtil::IsNewerOrder(rec.openTime, rec.ticket, m_sellNewestTime, m_sellNewestTicket))
              {
               m_sellNewestTime   = rec.openTime;
               m_sellNewestTicket = rec.ticket;
               m_sellNewestPrice  = rec.openPrice;
              }
           }
        }

      if(m_buyLots > 0.0)
         m_buyAvg = NormalizeDouble(buyPV / m_buyLots, Digits);
      if(m_sellLots > 0.0)
         m_sellAvg = NormalizeDouble(sellPV / m_sellLots, Digits);

      // Reconstruct activeBasketLevel safely after restarts
      if(CountOwnOrders() > 0)
        {
         int inferredMinLevel = CountOwnOrders() - 1;
         int bestLevel        = MathMax(m_activeBasketLevel, MathMax(m_maxOpenLevel, inferredMinLevel));
         if(bestLevel != m_activeBasketLevel)
           {
            m_activeBasketLevel = bestLevel;
            m_persist.SetVal(m_persist.BookKey(m_bookId, GV_BLEVEL), (double)m_activeBasketLevel);
           }
        }

      m_cacheDirty       = false;
      m_lastCacheRefresh = TimeCurrent();
     }

   void              RestoreOrCreateBasket()
     {
      int own = CountOwnOrders();
      m_previousOpenCount = own;
      if(own <= 0 || m_basketActive)
         return;

      datetime earliest = 0;
      for(int i = 0; i < m_buyCount; i++)
         if(earliest == 0 || m_buys[i].openTime < earliest)
            earliest = m_buys[i].openTime;
      for(int j = 0; j < m_sellCount; j++)
         if(earliest == 0 || m_sells[j].openTime < earliest)
            earliest = m_sells[j].openTime;

      m_basketId++;
      m_basketStart       = earliest;
      m_basketActive      = true;
      m_activeBasketLevel = MathMax(m_maxOpenLevel, own - 1);
      SaveBasketState();
     }

   // --- Deterministic History Scan ---
   void              UpdateHistoryState(const bool force)
     {
      int total = OrdersHistoryTotal();
      if(!force && total == m_lastHistoryTotal && (TimeCurrent() - m_lastHistoryScan) < 30)
         return;

      double   sessRealized   = 0.0;
      double   baskRealized   = 0.0;
      datetime newestObserved = m_lastCloseLogWatermark;

      for(int i = total - 1; i >= 0; i--)
        {
         if(!OrderSelect(i, SELECT_BY_POS, MODE_HISTORY))
            continue;
         int type = OrderType();
         if(type != OP_BUY && type != OP_SELL)
            continue;
         datetime closeTime = OrderCloseTime();
         if(closeTime <= 0)
            continue;
         if(!m_exec.MatchesBookOrder(m_bookId, m_magic))
            continue;

         double net = OrderProfit() + OrderSwap() + OrderCommission();
         if(closeTime >= m_sessionStart)
            sessRealized += net;
         if(m_basketActive && OrderOpenTime() >= m_basketStart)
            baskRealized += net;

         int ticket = OrderTicket();
         if(closeTime >= m_lastCloseLogWatermark && !WasCloseLoggedRecently(ticket))
           {
            RecordCloseLogged(ticket);
            if(closeTime > newestObserved)
               newestObserved = closeTime;
            m_logger.LogTrade(m_bookId, m_magic, "HISTORY-CLOSE", ticket, OrderLots(),
                              OrderClosePrice(), OrderStopLoss(), OrderTakeProfit(),
                              InferBrokerCloseReason() + " net=" + DoubleToString(net, 2));
           }
        }

      m_sessionRealized       = sessRealized;
      m_basketRealized        = baskRealized;
      m_lastCloseLogWatermark = newestObserved;
      m_lastHistoryTotal      = total;
      m_lastHistoryScan       = TimeCurrent();
      RecomputeSessionDD();
     }

   void              RecomputeSessionDD()
     {
      double net = m_sessionRealized + m_floatingPL;
      if(net > m_sessionPeakNet)
        {
         m_sessionPeakNet = net;
         m_persist.SetVal(m_persist.BookKey(m_bookId, GV_SPEAK), net);
        }
      double denom   = MathMax(MathMax(m_sessionBaseBalance, AccountBalance()), 1.0);
      m_sessionDDPct = MathMax(0.0, (m_sessionPeakNet - net) / denom * 100.0);
     }

   void              FinalizeBasket()
     {
      if(!m_basketActive)
         return;
      UpdateHistoryState(true);
      double realized = m_basketRealized;

      if(InpDbLots == LOT_RECOVERY)
        {
         if(realized < 0.0)
            m_nextRecoveryLot = m_market.NormalizeLot(MathMax(BaseLots(), m_nextRecoveryLot) * InpMultiplier, InpRoundLotsNearest);
         else
            m_nextRecoveryLot = m_market.NormalizeLot(BaseLots(), InpRoundLotsNearest);

         if(InpMaxRecoveryLot > 0.0 && m_nextRecoveryLot > InpMaxRecoveryLot)
            m_nextRecoveryLot = m_market.NormalizeLot(InpMaxRecoveryLot, false);

         m_persist.SetVal(m_persist.BookKey(m_bookId, GV_NEXTLOT), m_nextRecoveryLot);
        }

      m_basketActive          = false;
      m_basketStart           = 0;
      m_basketRealized        = 0.0;
      m_activeBasketLevel     = 0;
      m_postHarvestPrice      = 0.0;
      m_postHarvestClosedSide = -1;
      SaveBasketState();

      m_closeFailStreak = 0;
      ClearPendingClose();
      m_logger.LogTrade(m_bookId, m_magic, "BASKET-END", 0, 0.0, 0.0, 0.0, 0.0,
                        "basket #" + IntegerToString(m_basketId) + " realized=" + DoubleToString(realized, 2));
     }

   // --- Lot Sizing ---
   double            CalculateRawLot(const int levelIndex) const
     {
      if(InpDbLots == LOT_MULTIPLIER)
         return BaseLots() * MathPow(InpMultiplier, levelIndex);
      if(InpDbLots == LOT_RECOVERY)
        {
         double base = (m_nextRecoveryLot > 0.0) ? m_nextRecoveryLot : BaseLots();
         return base * MathPow(InpMultiplier, levelIndex);
        }
      return BaseLots();
     }

   double            CalculateLotSize(const int levelIndex) const
     {
      double lot = m_market.NormalizeLot(CalculateRawLot(levelIndex), InpRoundLotsNearest);
      double cap = PerOrderCap();
      if(cap > 0.0 && lot > cap)
         lot = m_market.NormalizeLot(cap, false);
      return lot;
     }

   bool              CheckExposureAllows(const double lot, const int cmd,
                                         const double totalAccountLots,
                                         const double totalAccountNotional) const
     {
      if(lot <= 0.0)
         return false;
      if(InpMaxTotalLots > 0.0 && (totalAccountLots + lot) > (InpMaxTotalLots + LOT_EPSILON))
         return false;

      double price       = (cmd == OP_BUY) ? Ask : Bid;
      double addNotional = m_market.OrderNotionalDeposit(lot, price);
      if(InpMaxNotionalPerBook > 0.0 && (m_notional + addNotional) > InpMaxNotionalPerBook)
         return false;
      if(InpMaxNotionalTotal > 0.0 && (totalAccountNotional + addNotional) > InpMaxNotionalTotal)
         return false;

      if(AccountFreeMarginCheck(Symbol(), cmd, lot) <= 0.0)
         return false;
      return true;
     }

   // --- Safe Order Entry & Netting Probe ---
   int               OpenProtectedMarketOrder(const int cmd, const double lot, const string comment,
         const double totalAcctLots, const double totalAcctNotional)
     {
      if(!m_market.IsAtrValid() || !m_exec.IsTradeContextUsable())
         return -1;
      if(!CheckExposureAllows(lot, cmd, totalAcctLots, totalAcctNotional))
         return -1;

      int ownBefore = CountOwnOrders();
      int oppBefore = (cmd == OP_BUY) ? m_sellCount : m_buyCount;

      RefreshRates();
      double entry = (cmd == OP_BUY) ? Ask : Bid;
      double sl    = 0.0;
      double tp    = 0.0;
      if(InpHardSL_ATR > 0.0)
         sl = (cmd == OP_BUY) ? (entry - m_market.AtrDistance(InpHardSL_ATR))
              : (entry + m_market.AtrDistance(InpHardSL_ATR));
      if(InpIndivTP > 0.0)
         tp = (cmd == OP_BUY) ? (entry + m_market.AtrDistance(InpIndivTP))
              : (entry - m_market.AtrDistance(InpIndivTP));

      int ticket = m_exec.SendMarketAttempt(m_magic, cmd, lot, sl, tp, comment);
      if(ticket > 0)
        {
         ProbeNetting(ownBefore, oppBefore);
         double fillPrice = OrderSelect(ticket, SELECT_BY_TICKET) ? OrderOpenPrice() : entry;
         m_logger.LogTrade(m_bookId, m_magic, "OPEN", ticket, lot, fillPrice, sl, tp, comment);
         return ticket;
        }

      // Two-step Market Execution (ECN) fallback when broker rejects attached SL/TP on OrderSend
      if(ticket == -2)
        {
         ticket = m_exec.SendMarketAttempt(m_magic, cmd, lot, 0.0, 0.0, comment);
         if(ticket <= 0)
            return -1;
         if(m_exec.SafeOrderModify(m_bookId, m_magic, ticket, sl, tp, false))
           {
            ProbeNetting(ownBefore, oppBefore);
            double fillPrice2 = OrderSelect(ticket, SELECT_BY_TICKET) ? OrderOpenPrice() : entry;
            m_logger.LogTrade(m_bookId, m_magic, "OPEN-ECN", ticket, lot, fillPrice2, sl, tp, comment);
            return ticket;
           }
         if(InpRequireBrokerSL)
           {
            if(OrderSelect(ticket, SELECT_BY_TICKET) &&
               m_exec.SafeOrderClose(m_bookId, m_magic, ticket, OrderLots(), "unprotected-revert"))
               return -1;
            EnterProtectionFault("unprotected ECN order #" + IntegerToString(ticket));
            return -1;
           }
         return ticket;
        }
      return -1;
     }

   void              ProbeNetting(const int ownBefore, const int oppBefore)
     {
      if(m_nettingDetected || m_bookId != BOOK_PENDULUM || oppBefore <= 0)
         return;
      RefreshCache();
      int ownAfter = CountOwnOrders();
      if(ownAfter == ownBefore + 1)
         return;

      m_nettingDetected = true;
      m_stateReason     = "netting detected - pendulum blocked";
      Alert("HOKKY V12 CRITICAL: Broker netted opposing positions (", ownBefore, " -> ", ownAfter, "). Pendulum disabled.");
      m_logger.LogTrade(m_bookId, m_magic, "NETTING-FAULT", 0, 0.0, 0.0, 0.0, 0.0,
                        IntegerToString(ownBefore) + "->" + IntegerToString(ownAfter));
     }

   // --- Trading Strategy Execution ---
   void              ProcessTrading(const double totalAcctLots, const double totalAcctNotional)
     {
      if(!m_market.IsAtrValid() || !m_exec.IsTradeContextUsable())
         return;
      if(!InpAllowNewBaskets && !InpAllowAddons)
         return;
      if(m_initialTradesCount >= InpLoop)
         return;
      if(m_bookId == BOOK_PENDULUM && InpBlockOnNetting && m_nettingDetected)
         return;
      if(!m_market.IsWithinTradingHours() || m_market.IsQuietHour() || !m_market.SpreadAcceptable())
         return;

      int own = CountOwnOrders();
      if(own == 0)
        {
         if(InpAllowNewBaskets && m_market.RegimeAllowsBook(m_bookId))
            TryOpenInitialBasket(totalAcctLots, totalAcctNotional);
         return;
        }

      if(own >= MaxLevel() || !InpAllowAddons)
         return;

      if(m_bookId == BOOK_PENDULUM)
         ProcessPendulumAddons(totalAcctLots, totalAcctNotional);
      else
         ProcessClassicAddons(totalAcctLots, totalAcctNotional);
     }

   void              TryOpenInitialBasket(const double totalAcctLots, const double totalAcctNotional)
     {
      double close2 = iClose(Symbol(), Period(), 2);
      double close1 = iClose(Symbol(), Period(), 1);
      if(close2 <= 0.0 || close1 <= 0.0 || MathAbs(close2 - close1) < Point * 0.5)
         return;

      int cmd = (close2 > close1) ? OP_SELL : OP_BUY;
      if(InpUseTrendFilter && !m_market.IsTrendAligned(cmd))
         return;

      if(InpAltGateMode == ALT_GATE_PER_BOOK && m_lastInitDirection != DIR_NONE && cmd == m_lastInitDirection)
        {
         m_logger.WarnThrottled(m_bookId, "L0 blocked by per-book alternation gate.");
         return;
        }
      if(InpAltGateMode == ALT_GATE_SHARED)
        {
         int prevShared = m_persist.GetSharedLastDir();
         if(prevShared != DIR_NONE && cmd == prevShared)
           {
            m_logger.WarnThrottled(m_bookId, "L0 blocked by shared alternation gate.");
            return;
           }
        }

      m_basketId++;
      m_basketStart           = TimeCurrent();
      m_basketActive          = true;
      m_basketRealized        = 0.0;
      m_activeBasketLevel     = 0;
      m_postHarvestPrice      = 0.0;
      m_postHarvestClosedSide = -1;
      SaveBasketState();

      double lot    = CalculateLotSize(0);
      int    ticket = OpenProtectedMarketOrder(cmd, lot, BuildOrderComment(0), totalAcctLots, totalAcctNotional);
      if(ticket > 0)
        {
         m_initialTradesCount++;
         m_lastInitDirection = cmd;
         m_persist.SetVal(m_persist.BookKey(m_bookId, GV_LASTDIR), (double)cmd);
         m_persist.SetSharedLastDir(cmd);
         RefreshCache();
         m_previousOpenCount = CountOwnOrders();
         m_protectionDirty   = true;
        }
      else
         if(CountOwnOrders() == 0)
           {
            m_basketActive = false;
            m_basketStart  = 0;
            SaveBasketState();
           }
     }

   void              ProcessClassicAddons(const double totalAcctLots, const double totalAcctNotional)
     {
      if(m_buyCount > 0 && m_sellCount > 0)
         return;
      double distance = m_market.AtrDistance(InpDistance);
      if(distance <= 0.0)
         return;

      int  addonCmd    = -1;
      bool hitDistance = false;
      if(m_buyCount > 0 && m_buyNewestPrice > 0.0 && (m_buyNewestPrice - Ask) >= distance)
        {
         hitDistance = true;
         addonCmd    = OP_BUY;
        }
      else
         if(m_sellCount > 0 && m_sellNewestPrice > 0.0 && (Bid - m_sellNewestPrice) >= distance)
           {
            hitDistance = true;
            addonCmd    = OP_SELL;
           }

      if(!hitDistance)
         return;
      if(InpUseTrendFilter && InpTrendFilterAddons && !m_market.IsTrendAligned(addonCmd))
         return;

      TryOpenAddon(addonCmd, totalAcctLots, totalAcctNotional);
     }

   void              ProcessPendulumAddons(const double totalAcctLots, const double totalAcctNotional)
     {
      if(!InpAllowBothDirections)
         return;
      if(m_lastHedgeOffset > 0 && (TimeCurrent() - m_lastHedgeOffset) < InpPostHarvestHoldSec)
         return;

      double distance = m_market.AtrDistance(InpDistance);
      if(distance <= 0.0)
         return;

      int    newestType  = -1;
      double anchorPrice = 0.0;

      if(CHokkyUtil::IsNewerOrder(m_buyNewestTime, m_buyNewestTicket, m_sellNewestTime, m_sellNewestTicket))
        {
         newestType  = OP_BUY;
         anchorPrice = m_buyNewestPrice;
        }
      else
         if(m_sellCount > 0)
           {
            newestType  = OP_SELL;
            anchorPrice = m_sellNewestPrice;
           }

      if(newestType < 0 || anchorPrice <= 0.0)
         return;

      int  addonCmd    = -1;
      bool hitDistance = false;
      if(newestType == OP_BUY)
        {
         double refPrice = (m_postHarvestClosedSide == OP_SELL && m_postHarvestPrice > 0.0)
                           ? MathMin(anchorPrice, m_postHarvestPrice)
                           : anchorPrice;
         if((refPrice - Ask) >= distance)
           {
            hitDistance = true;
            addonCmd    = OP_SELL;
           }
        }
      else
        {
         double refPrice = (m_postHarvestClosedSide == OP_BUY && m_postHarvestPrice > 0.0)
                           ? MathMax(anchorPrice, m_postHarvestPrice)
                           : anchorPrice;
         if((Bid - refPrice) >= distance)
           {
            hitDistance = true;
            addonCmd    = OP_BUY;
           }
        }

      if(!hitDistance)
         return;
      if(InpUseTrendFilter && InpTrendFilterAddons && !m_market.IsTrendAligned(addonCmd))
         return;

      TryOpenAddon(addonCmd, totalAcctLots, totalAcctNotional);
     }

   void              TryOpenAddon(const int cmd, const double totalAcctLots, const double totalAcctNotional)
     {
      int baseLevel = (CountOwnOrders() > 0) ? MathMax(m_maxOpenLevel, CountOwnOrders() - 1) : m_activeBasketLevel;
      int newLevel  = MathMin(baseLevel + 1, MaxLevel() - 1);
      if(CountOwnOrders() >= MaxLevel())
         return;

      double lot = CalculateLotSize(newLevel);
      if(InpHaltAddonsWhenCapped && newLevel > 0)
        {
         double capLimit   = PerOrderCap();
         double rawLot     = CalculateRawLot(newLevel);
         bool   capClamped = (capLimit > 0.0 && rawLot >= capLimit - LOT_EPSILON);
         if(capClamped)
           {
            double prevLot = CalculateLotSize(newLevel - 1);
            if(lot <= prevLot + LOT_EPSILON)
              {
               m_logger.WarnThrottled(m_bookId, "Addon halted at level " + IntegerToString(newLevel) + " (per-order lot cap reached).");
               return;
              }
           }
        }

      int ticket = OpenProtectedMarketOrder(cmd, lot, BuildOrderComment(newLevel), totalAcctLots, totalAcctNotional);
      if(ticket > 0)
        {
         m_activeBasketLevel     = newLevel;
         m_postHarvestPrice      = 0.0;
         m_postHarvestClosedSide = -1;
         SaveBasketState();
         RefreshCache();
         m_previousOpenCount = CountOwnOrders();
         m_protectionDirty   = true;
        }
     }

   // --- Hedge Offset, DD Reduction, Logical Exits & Trailing ---
   void              ApplyHedgeOffset()
     {
      if(m_bookId != BOOK_PENDULUM || !InpUseHedgeOffset)
         return;
      if(m_pendingMode != CLOSE_NONE)
         return;
      if(InpBlockOnNetting && m_nettingDetected)
         return;
      if(m_buyCount == 0 || m_sellCount == 0)
         return;
      if((TimeCurrent() - m_lastHedgeOffset) < InpHedgeOffsetCooldown)
         return;
      if(InpHedgeOffsetMinProfit <= 0.0 || InpHedgeOffsetMaxLoss <= 0.0)
         return;

      double scale = 1.0;
      if(InpHedgeOffsetUnit == UNIT_PCT_BAL)
         scale = AccountBalance() / 100.0;
      if(InpHedgeOffsetUnit == UNIT_PCT_EQ)
         scale = AccountEquity()  / 100.0;

      double minProfit = InpHedgeOffsetMinProfit * scale;
      double maxLoss   = InpHedgeOffsetMaxLoss   * scale;

      bool buyLosing  = (m_buyPL  <= -maxLoss);
      bool sellLosing = (m_sellPL <= -maxLoss);
      bool buyWin     = (m_buyPL  >=  minProfit);
      bool sellWin    = (m_sellPL >=  minProfit);

      if(buyLosing && sellWin)
        {
         m_lastHedgeOffset       = TimeCurrent();
         m_postHarvestPrice      = Ask;
         m_postHarvestClosedSide = OP_SELL;
         m_logger.LogTrade(m_bookId, m_magic, "HEDGE-OFFSET", 0, 0.0, Ask, 0.0, 0.0,
                           "harvest SELL +" + DoubleToString(m_sellPL, 2) + " vs BUY " + DoubleToString(m_buyPL, 2));
         TriggerCloseSide(OP_SELL, "hedge offset: harvest winning SELL");
        }
      else
         if(sellLosing && buyWin)
           {
            m_lastHedgeOffset       = TimeCurrent();
            m_postHarvestPrice      = Bid;
            m_postHarvestClosedSide = OP_BUY;
            m_logger.LogTrade(m_bookId, m_magic, "HEDGE-OFFSET", 0, 0.0, Bid, 0.0, 0.0,
                              "harvest BUY +" + DoubleToString(m_buyPL, 2) + " vs SELL " + DoubleToString(m_sellPL, 2));
            TriggerCloseSide(OP_BUY, "hedge offset: harvest winning BUY");
           }
     }

   void              ApplyDrawdownReduction()
     {
      if(!InpUseDrawdownReduction || m_pendingMode != CLOSE_NONE)
         return;
      if(m_buyCount == 0 || m_sellCount == 0)
         return;
      double netPL = m_buyPL + m_sellPL;
      if(netPL >= InpDDReductionMinProfit)
        {
         m_logger.LogTrade(m_bookId, m_magic, "DD-REDUCTION", 0, 0.0, 0.0, 0.0, 0.0,
                           "netPL=$" + DoubleToString(netPL, 2));
         TriggerCloseAll("DD reduction: hedged basket net positive", false);
        }
     }

   bool              ManageLogicalExits()
     {
      if(m_pendingMode != CLOSE_NONE || CountOwnOrders() == 0)
         return false;

      double basketTP = m_market.AtrDistance(InpTP);
      double basketSL = m_market.AtrDistance(InpBasketSL_ATR);
      double slBuf    = basketSL * InpBasketSLBufferPct;
      double effBaskSL = (InpBasketSLBufferDir == SLBUF_EXTRA_ROOM) ? (basketSL + slBuf) : MathMax(0.0, basketSL - slBuf);

      bool isDualLegged = (m_buyCount > 0 && m_sellCount > 0);

      if(m_buyCount > 0)
        {
         if(InpUseBasketTP && basketTP > 0.0 && Bid >= (m_buyAvg + basketTP))
           {
            TriggerCloseSide(OP_BUY, "buy basket ATR TP");
            return true;
           }
         if(InpUseBasketSL && effBaskSL > 0.0 && Bid <= (m_buyAvg - effBaskSL))
           {
            if(isDualLegged)
               TriggerCloseAll("pendulum buy leg breached basket SL", false);
            else
               TriggerCloseSide(OP_BUY, "buy basket ATR SL");
            return true;
           }
        }

      if(m_sellCount > 0)
        {
         if(InpUseBasketTP && basketTP > 0.0 && Ask <= (m_sellAvg - basketTP))
           {
            TriggerCloseSide(OP_SELL, "sell basket ATR TP");
            return true;
           }
         if(InpUseBasketSL && effBaskSL > 0.0 && Ask >= (m_sellAvg + effBaskSL))
           {
            if(isDualLegged)
               TriggerCloseAll("pendulum sell leg breached basket SL", false);
            else
               TriggerCloseSide(OP_SELL, "sell basket ATR SL");
            return true;
           }
        }

      bool   acted   = false;
      double softSL  = m_market.AtrDistance(InpSL);
      double indivTP = m_market.AtrDistance(InpIndivTP);
      double hardSL  = m_market.AtrDistance(InpHardSL_ATR);

      for(int i = 0; i < m_buyCount; i++)
        {
         bool hitSoft = (softSL  > 0.0 && Bid <= (m_buys[i].openPrice - softSL));
         bool hitTP   = (indivTP > 0.0 && Bid >= (m_buys[i].openPrice + indivTP));
         bool hitHard = (hardSL  > 0.0 && Bid <= (m_buys[i].openPrice - hardSL));
         if((hitSoft || hitTP || hitHard) &&
            m_exec.SafeOrderClose(m_bookId, m_magic, m_buys[i].ticket, m_buys[i].lots, "logical-exit"))
            acted = true;
        }

      for(int j = 0; j < m_sellCount; j++)
        {
         bool hitSoft = (softSL  > 0.0 && Ask >= (m_sells[j].openPrice + softSL));
         bool hitTP   = (indivTP > 0.0 && Ask <= (m_sells[j].openPrice - indivTP));
         bool hitHard = (hardSL  > 0.0 && Ask >= (m_sells[j].openPrice + hardSL));
         if((hitSoft || hitTP || hitHard) &&
            m_exec.SafeOrderClose(m_bookId, m_magic, m_sells[j].ticket, m_sells[j].lots, "logical-exit"))
            acted = true;
        }

      if(InpUseTrailingStop)
         ApplyTrailingStops();

      return acted;
     }

   void              ApplyTrailingStops()
     {
      if(!m_market.IsAtrValid())
         return;
      double startDist = m_market.AtrDistance(InpTrailStartATR);
      double trailDist = m_market.AtrDistance(InpTrailDistanceATR);
      double stepPrice = InpTrailStepPoints * Point;
      if(startDist <= 0.0 || trailDist <= 0.0)
         return;

      RefreshRates();
      for(int i = 0; i < m_buyCount; i++)
         TrailSingleOrder(m_buys[i], startDist, trailDist, stepPrice);
      for(int j = 0; j < m_sellCount; j++)
         TrailSingleOrder(m_sells[j], startDist, trailDist, stepPrice);
     }

   void              TrailSingleOrder(const SOrderRecord &ord, const double startDist,
                                      const double trailDist, const double stepPrice)
     {
      bool   isBuy  = (ord.type == OP_BUY);
      double profit = isBuy ? (Bid - ord.openPrice) : (ord.openPrice - Ask);
      if(profit < startDist)
         return;

      double newSL = isBuy ? m_market.NormalizePrice(Bid - trailDist)
                     : m_market.NormalizePrice(Ask + trailDist);
      if(newSL <= 0.0)
         return;
      if(isBuy  && newSL <= ord.openPrice)
         return;
      if(!isBuy && newSL >= ord.openPrice)
         return;

      if(isBuy  && ord.currentSL > 0.0 && (newSL - ord.currentSL) < stepPrice)
         return;
      if(!isBuy && ord.currentSL > 0.0 && (ord.currentSL - newSL) < stepPrice)
         return;

      if(m_exec.SafeOrderModify(m_bookId, m_magic, ord.ticket, newSL, ord.currentTP, true))
         m_logger.LogTrailThrottled(m_bookId, m_magic, ord.ticket, ord.lots,
                                    isBuy ? Bid : Ask, newSL, ord.currentTP,
                                    isBuy ? "buy trail" : "sell trail");
     }

   // --- Broker Protection Reconciliation (Repairs ONLY Missing Stops) ---
   void              ReconcileBrokerProtection()
     {
      if(!m_protectionDirty && TimeCurrent() < m_nextRepairTime)
         return;
      if(!m_market.IsAtrValid() || !m_exec.IsTradeContextUsable())
        {
         m_nextRepairTime = TimeCurrent() + PROTECTION_REPAIR_BAD;
         return;
        }

      RefreshRates();
      bool allGood = true;
      for(int i = 0; i < m_buyCount; i++)
        {
         if(!ReconcileSingleOrder(m_buys[i]))
            allGood = false;
         if(m_state == EA_CLOSE_ALL_PENDING || m_state == EA_PROTECTION_FAULT)
            return;
        }
      for(int j = 0; j < m_sellCount; j++)
        {
         if(!ReconcileSingleOrder(m_sells[j]))
            allGood = false;
         if(m_state == EA_CLOSE_ALL_PENDING || m_state == EA_PROTECTION_FAULT)
            return;
        }

      m_protectionDirty = !allGood;
      m_nextRepairTime  = TimeCurrent() + (allGood ? PROTECTION_REPAIR_OK : PROTECTION_REPAIR_BAD);
     }

   bool              ReconcileSingleOrder(const SOrderRecord &ord)
     {
      bool needSL = (InpHardSL_ATR > 0.0 && ord.currentSL <= 0.0);
      bool needTP = (InpIndivTP    > 0.0 && ord.currentTP <= 0.0);
      if(!needSL && !needTP)
         return true;

      double sl = ord.currentSL;
      double tp = ord.currentTP;
      if(needSL)
         sl = (ord.type == OP_BUY) ? (ord.openPrice - m_market.AtrDistance(InpHardSL_ATR))
              : (ord.openPrice + m_market.AtrDistance(InpHardSL_ATR));
      if(needTP)
         tp = (ord.type == OP_BUY) ? (ord.openPrice + m_market.AtrDistance(InpIndivTP))
              : (ord.openPrice - m_market.AtrDistance(InpIndivTP));

      if(needSL && sl > 0.0)
        {
         bool breached = (ord.type == OP_BUY  && Bid <= sl) ||
                         (ord.type == OP_SELL && Ask >= sl);
         if(breached)
           {
            if(m_exec.SafeOrderClose(m_bookId, m_magic, ord.ticket, ord.lots, "naked-emergency-sl"))
               return true;
            EnterProtectionFault("naked order #" + IntegerToString(ord.ticket) + " breached SL & close failed");
            return false;
           }
        }
      return m_exec.SafeOrderModify(m_bookId, m_magic, ord.ticket, sl, tp, true);
     }

   // --- Per-Book Risk Stops ---
   bool              CheckBookRiskStops()
     {
      int open = CountOwnOrders();
      if(InpMaxBasketLossMoney > 0.0 && open > 0 && m_floatingPL <= -InpMaxBasketLossMoney)
        {
         TriggerRiskStop("basket money stop", InpCloseAllOnDDStop);
         return true;
        }
      UpdateHistoryState(false);
      if(InpMaxSessionDDPct > 0.0 && m_sessionDDPct >= InpMaxSessionDDPct)
        {
         TriggerRiskStop("session DD breach", InpCloseAllOnDDStop);
         return true;
        }
      return false;
     }

   void              TriggerRiskStop(const string reason, const bool closeOrders)
     {
      m_stateReason = reason;
      m_logger.LogTrade(m_bookId, m_magic, "RISKSTOP", 0, 0.0, 0.0, 0.0, 0.0, reason);
      if(closeOrders && CountOwnOrders() > 0)
         TriggerCloseAll(reason, true);
      else
         LatchEquityStop(reason);
     }

   // --- Async Close Finite State Machine ---
   void              ClearPendingClose()
     {
      m_pendingMode       = CLOSE_NONE;
      m_pendingSide       = -1;
      m_pendingReason     = "";
      m_pendingLatchAfter = false;
      m_pendingStartTime  = 0;
     }

   void              TriggerCloseSide(const int side, const string reason)
     {
      if(m_pendingMode == CLOSE_ALL)
         return;
      m_pendingMode       = CLOSE_SIDE;
      m_pendingSide       = side;
      m_pendingReason     = reason;
      m_pendingLatchAfter = false;
      m_pendingStartTime  = TimeCurrent();
      m_state             = EA_CLOSE_SIDE_PENDING;
      m_stateReason       = reason;
      m_logger.LogTrade(m_bookId, m_magic, "SIDE-EXIT", 0, 0.0, 0.0, 0.0, 0.0, reason);
     }

   void              TriggerCloseAll(const string reason, const bool latchAfter)
     {
      m_pendingMode       = CLOSE_ALL;
      m_pendingSide       = -1;
      m_pendingReason     = reason;
      m_pendingLatchAfter = latchAfter;
      m_pendingStartTime  = TimeCurrent();
      m_state             = EA_CLOSE_ALL_PENDING;
      m_stateReason       = reason;
      m_logger.LogTrade(m_bookId, m_magic, "BASKET-EXIT", 0, 0.0, 0.0, 0.0, 0.0, reason);
     }

   void              EnterProtectionFault(const string reason)
     {
      m_state       = EA_PROTECTION_FAULT;
      m_stateReason = reason;
      Alert("HOKKY V12 [", CHokkyUtil::BookName(m_bookId), "]: ", reason);
      if(CountOwnOrders() > 0)
         TriggerCloseAll(reason, true);
      else
         LatchEquityStop(reason);
     }

   void              DriveCloseFSM()
     {
      if(m_state == EA_PROTECTION_FAULT && m_pendingMode == CLOSE_NONE)
        {
         if(CountOwnOrders() == 0)
           {
            LatchEquityStop(m_stateReason);
            return;
           }
         TriggerCloseAll(m_stateReason, true);
        }

      if(m_pendingMode == CLOSE_NONE)
         return;

      if(m_pendingMode == CLOSE_SIDE)
        {
         bool done = ExecuteCloseSidePass(m_pendingSide);
         if(done)
           {
            int remainingOpp = (m_pendingSide == OP_BUY) ? m_sellCount : m_buyCount;
            int closedSide   = m_pendingSide;
            if(remainingOpp > 0)
              {
               ClearPendingClose();
               m_state       = EA_RUNNING;
               m_stateReason = "side closed, basket live";
               m_logger.LogTrade(m_bookId, m_magic, "SIDE-END", 0, 0.0, 0.0, 0.0, 0.0,
                                 "side=" + CHokkyUtil::SideText(closedSide));
              }
            else
              {
               FinalizeBasket();
               m_state = m_market.IsAtrValid() ? EA_RUNNING : EA_WAIT_ATR;
              }
           }
         else
            if(m_closeFailStreak > InpMaxCloseFailures)
              {
               Print("HOKKY V12 [", CHokkyUtil::BookName(m_bookId), "]: Escalating failed side-close to full close.");
               TriggerCloseAll("side-close escalated: " + m_pendingReason, true);
              }
        }
      else
         if(m_pendingMode == CLOSE_ALL)
           {
            bool done = ExecuteCloseAllPass();
            if(done && CountOwnOrders() == 0)
              {
               bool   latch  = m_pendingLatchAfter;
               string reason = m_pendingReason;
               FinalizeBasket();
               if(latch)
                  LatchEquityStop(reason);
               else
                 {
                  m_state       = m_market.IsAtrValid() ? EA_RUNNING : EA_WAIT_ATR;
                  m_stateReason = "basket closed";
                 }
              }
           }
     }

   bool              ExecuteCloseSidePass(const int side)
     {
      if((side != OP_BUY && side != OP_SELL) || !m_exec.IsTradeContextUsable())
         return false;
      int target = (side == OP_BUY) ? m_buyCount : m_sellCount;
      if(target == 0)
         return true;

      int failures = 0;
      for(int i = OrdersTotal() - 1; i >= 0; i--)
        {
         if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
            continue;
         if(OrderType() != side || !m_exec.MatchesBookOrder(m_bookId, m_magic))
            continue;
         int    ticket = OrderTicket();
         double lots   = OrderLots();
         if(m_exec.SafeOrderClose(m_bookId, m_magic, ticket, lots, "close-side"))
            RecordCloseLogged(ticket);
         else
            failures++;
        }

      RefreshCache();
      int remaining = (side == OP_BUY) ? m_buyCount : m_sellCount;
      if(remaining == 0)
         m_closeFailStreak = 0;
      else
         m_closeFailStreak += MathMax(failures, 1);
      return (remaining == 0);
     }

   bool              ExecuteCloseAllPass()
     {
      if(!m_exec.IsTradeContextUsable())
         return false;

      // Step 1: Pair opposing positions via OrderCloseBy to save spread & margin
      if(InpUseOrderCloseBy && m_buyCount > 0 && m_sellCount > 0)
        {
         int pairAttempts = MathMin(m_buyCount, m_sellCount);
         for(int p = 0; p < pairAttempts; p++)
           {
            RefreshCache();
            if(m_buyCount == 0 || m_sellCount == 0)
               break;
            if(!m_exec.TryCloseHedgedPair(m_bookId, m_magic, m_buys[0].ticket, m_sells[0].ticket))
               break;
           }
         RefreshCache();
        }

      // Step 2: Close all remaining tickets
      int failures = 0;
      for(int i = OrdersTotal() - 1; i >= 0; i--)
        {
         if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
            continue;
         int type = OrderType();
         if((type != OP_BUY && type != OP_SELL) || !m_exec.MatchesBookOrder(m_bookId, m_magic))
            continue;
         int    ticket = OrderTicket();
         double lots   = OrderLots();
         if(m_exec.SafeOrderClose(m_bookId, m_magic, ticket, lots, "close-all"))
            RecordCloseLogged(ticket);
         else
            failures++;
        }

      RefreshCache();
      if(CountOwnOrders() == 0)
         m_closeFailStreak = 0;
      else
         m_closeFailStreak += MathMax(failures, 1);
      return (CountOwnOrders() == 0);
     }

   // --- Per-Tick Orchestration for This Isolated Book ---
   void              OnBookTick(const bool newAtrBar, const double totalAcctLots, const double totalAcctNotional)
     {
      if(!m_enabled)
         return;

      if(newAtrBar)
         m_protectionDirty = true;

      if(m_cacheDirty || newAtrBar || (TimeCurrent() - m_lastCacheRefresh) >= CACHE_REFRESH_SEC)
         RefreshCache();

      if(InpUseRealtimeSessionDD)
         RecomputeSessionDD();

      if(m_previousOpenCount > 0 && CountOwnOrders() == 0)
         FinalizeBasket();
      m_previousOpenCount = CountOwnOrders();

      UpdateHistoryState(false);

      if(m_state == EA_CLOSE_SIDE_PENDING || m_state == EA_CLOSE_ALL_PENDING || m_state == EA_PROTECTION_FAULT)
        {
         DriveCloseFSM();
         return;
        }
      if(m_state == EA_VERSION_MISMATCH)
         return;

      CheckLatchRelease();
      if(IsEquityStopLatched())
        {
         m_state = EA_DD_LATCHED;
         return;
        }

      if(CheckBookRiskStops())
         return;

      if(!m_market.IsAtrValid())
        {
         m_state       = EA_WAIT_ATR;
         m_stateReason = "waiting for ATR";
         return;
        }

      if(m_bookId == BOOK_PENDULUM)
         ApplyHedgeOffset();
      ApplyDrawdownReduction();

      if(ManageLogicalExits())
        {
         RefreshCache();
         return;
        }

      ReconcileBrokerProtection();
      if(m_state == EA_PROTECTION_FAULT || m_state == EA_CLOSE_ALL_PENDING)
         return;

      m_state       = EA_RUNNING;
      m_stateReason = "monitoring";

      if(Time[0] != m_lastBarTime)
        {
         m_lastBarTime = Time[0];
         ProcessTrading(totalAcctLots, totalAcctNotional);
        }
     }
  };

//====================================================================
// 9. MVC READ-ONLY CHART DASHBOARD PRESENTER
//====================================================================
class CDashboardView
  {
private:
   string            m_objPrefix;
   datetime          m_lastRender;

   void              SetLabel(const string id, const int x, const int y,
                              const string text, const color clr, const int fontSize) const
     {
      string name = m_objPrefix + id;
      if(ObjectFind(0, name) < 0)
        {
         if(!ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0))
            return;
         ObjectSetInteger(0, name, OBJPROP_CORNER,     CORNER_LEFT_UPPER);
         ObjectSetInteger(0, name, OBJPROP_XDISTANCE,  x);
         ObjectSetInteger(0, name, OBJPROP_YDISTANCE,  y);
         ObjectSetInteger(0, name, OBJPROP_SELECTABLE, 0);
         ObjectSetInteger(0, name, OBJPROP_HIDDEN,     1);
         ObjectSetString(0,  name, OBJPROP_FONT,       "Consolas");
        }
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
      ObjectSetInteger(0, name, OBJPROP_COLOR,    clr);
      ObjectSetString(0,  name, OBJPROP_TEXT,     text);
     }

public:
                     CDashboardView()
     {
      m_objPrefix  = "";
      m_lastRender = 0;
     }

   void              Init(const int classicMagic)
     {
      m_objPrefix = "HK12_" + IntegerToString(classicMagic) + "_";
     }

   void              Cleanup()
     {
      if(m_objPrefix != "")
         ObjectsDeleteAll(ChartID(), m_objPrefix);
     }

   void              Render(const CMarketContext &market, const CBookEngine &classic,
                            const CBookEngine &pendulum, const CPersistenceManager &persist,
                            const bool force)
     {
      if(!InpUseDashboard)
         return;
      if(!force && (TimeCurrent() - m_lastRender) < DASHBOARD_THROTTLE_SEC)
         return;
      m_lastRender = TimeCurrent();

      int    x         = 12, y = 22, dy = 16, line = 0;
      string adxStr    = market.IsAdxValid() ? DoubleToString(market.GetAdx(), 1) : "n/a";
      bool   clasLive  = (classic.IsEnabled()  && market.RegimeAllowsClassic());
      bool   pendLive  = (pendulum.IsEnabled() && market.RegimeAllowsPendulum());

      SetLabel("00", x, y + dy * line++,
               "HOKKY V12 CLEAN | " + Symbol() + " M" + IntegerToString(Period()) +
               " | ADX(" + IntegerToString((int)InpTrendTimeframe) + "m)=" + adxStr +
               " [Split " + DoubleToString(InpADXThreshold, 1) + "]",
               clrWhite, 9);

      SetLabel("01", x, y + dy * line++,
               "REGIME  CLASSIC: " + (classic.IsEnabled() ? (clasLive ? "ACTIVE" : "standby") : "OFF") +
               "    PENDULUM: " + (pendulum.IsEnabled() ? (pendLive ? "ACTIVE" : "standby") : "OFF"),
               clasLive ? clrDodgerBlue : (pendLive ? clrTomato : clrSilver), 9);

      RenderBookBlock("10", x, y, dy, line, classic,  clrDodgerBlue);
      RenderBookBlock("14", x, y, dy, line, pendulum, clrTomato);

      int    totOrders   = classic.CountOwnOrders() + pendulum.CountOwnOrders();
      double totLots     = classic.GetTotalLots()   + pendulum.GetTotalLots();
      double totFloat    = classic.GetFloatingPL()  + pendulum.GetFloatingPL();
      double totNotional = classic.GetNotional()    + pendulum.GetNotional();
      double marginLvl   = (AccountMargin() > 0.0)  ? (AccountEquity() / AccountMargin() * 100.0) : 0.0;

      SetLabel("20", x, y + dy * line++,
               "ACC ord=" + IntegerToString(totOrders) +
               "  lots=" + DoubleToString(totLots, 2) + "/" + DoubleToString(InpMaxTotalLots, 2) +
               "  float=$" + DoubleToString(totFloat, 2) +
               "  not=$" + DoubleToString(totNotional, 0) +
               "  margin=" + (marginLvl > 0.0 ? DoubleToString(marginLvl, 1) + "%" : "n/a"),
               clrSilver, 9);

      string gateInfo = "DISABLED (Trend-Safe)";
      if(InpAltGateMode == ALT_GATE_SHARED)
        {
         int gd = persist.GetSharedLastDir();
         gateInfo = "SHARED next=" + (gd == OP_BUY ? "SELL" : (gd == OP_SELL ? "BUY" : "ANY"));
        }
      else
         if(InpAltGateMode == ALT_GATE_PER_BOOK)
           {
            gateInfo = "PER-BOOK";
           }

      SetLabel("21", x, y + dy * line++,
               "L0 Gate: " + gateInfo +
               " | Spread: " + DoubleToString(market.CurrentSpreadPoints(), 1) + " pts" +
               " | CloseBy: " + (InpUseOrderCloseBy ? "ON" : "OFF"),
               clrGold, 8);

      ChartRedraw();
     }

private:
   void              RenderBookBlock(const string baseId, const int x, const int y, const int dy,
                                     int &line, const CBookEngine &bk, const color accent) const
     {
      color headClr = bk.IsEnabled() ? accent : clrGray;
      string pendStr = (bk.GetPendingMode() == CLOSE_NONE) ? "none"
                       : ((bk.GetPendingMode() == CLOSE_SIDE) ? "side" : "all");

      SetLabel(baseId + "a", x, y + dy * line++,
               CHokkyUtil::BookName(bk.GetBookId()) +
               " [magic " + IntegerToString(bk.GetMagic()) + "] " +
               CHokkyUtil::StateText(bk.GetState()) +
               (bk.IsEquityStopLatched() ? " (LATCHED)" : "") +
               " - " + bk.GetStateReason(),
               headClr, 9);

      SetLabel(baseId + "b", x, y + dy * line++,
               "  ord=" + IntegerToString(bk.CountOwnOrders()) +
               " (B" + IntegerToString(bk.GetBuyCount()) + "/S" + IntegerToString(bk.GetSellCount()) + ")" +
               "  lots=" + DoubleToString(bk.GetTotalLots(), 2) +
               "  float=$" + DoubleToString(bk.GetFloatingPL(), 2) +
               "  notional=$" + DoubleToString(bk.GetNotional(), 0) +
               "  lvl=" + IntegerToString(bk.GetActiveLevel() + (bk.CountOwnOrders() > 0 ? 1 : 0)) + "/" + IntegerToString(bk.MaxLevel()),
               clrSilver, 8);

      SetLabel(baseId + "c", x, y + dy * line++,
               "  sessDD=" + DoubleToString(bk.GetSessionDDPct(), 2) + "%/" + DoubleToString(InpMaxSessionDDPct, 1) + "%" +
               "  basket #" + IntegerToString(bk.GetBasketId()) + (bk.IsBasketActive() ? " [LIVE]" : " [idle]") +
               "  pending=" + pendStr +
               "  closeFails=" + IntegerToString(bk.GetCloseFailStreak()) +
               (bk.IsNettingDetected() ? " [NETTING!]" : ""),
               bk.IsNettingDetected() ? clrRed : clrSilver, 8);
     }
  };

//====================================================================
// 10. APPLICATION SUPERVISOR (FACADE)
//====================================================================
class CHokkySupervisor
  {
private:
   CHokkyLogger        m_logger;
   CMarketContext      m_market;
   CPersistenceManager m_persist;
   CTradeExecutor      m_exec;
   CBookEngine         m_books[BOOK_COUNT];
   CDashboardView      m_dashboard;

   bool              ValidateInputs() const
     {
      if(InpMagicNumber < 0)
         return false;
      if(InpATRPeriod < 1 || InpDistance <= 0.0)
         return false;
      if(InpTP < 0.0 || InpIndivTP < 0.0 || InpBasketSL_ATR < 0.0)
         return false;
      if(InpSL < 0.0 || InpHardSL_ATR < 0.0)
         return false;
      if(InpLots <= 0.0 || InpMultiplier < 1.0 || InpMaxLevel < 1)
         return false;
      if(InpStartTrade < 0 || InpStartTrade > 23)
         return false;
      if(InpEndTrade   < 0 || InpEndTrade   > 24)
         return false;
      if(InpSlippage   < 0 || InpExitSlippage < 0)
         return false;
      if(InpLeaseStaleSeconds < 5)
         return false;
      if(InpRequireBrokerSL && InpHardSL_ATR <= 0.0)
         return false;
      if(InpUseBasketTP && InpTP <= 0.0)
         return false;
      if(InpUseTrailingStop && InpTrailDistanceATR <= 0.0)
         return false;
      if(InpUseTrailingStop && InpTrailStartATR < InpTrailDistanceATR)
         return false;
      if(InpMaxOrderLot <= 0.0 || InpHedgeOffsetMaxLoss <= 0.0)
         return false;
      if(InpUseADXRegime && InpADXThreshold <= 0.0)
         return false;
      if(InpUseQuietHours &&
         (InpQuietStartHour < 0 || InpQuietStartHour > 23 ||
          InpQuietEndHour   < 0 || InpQuietEndHour   > 24))
         return false;
      if(InpMaxBasketLossMoney < 0.0 || InpDDReductionMinProfit < 0.0)
         return false;
      if(InpBasketSLBufferPct  < 0.0 || InpBasketSLBufferPct >= 1.0)
         return false;

      if(m_market.NormalizeLot(m_books[BOOK_CLASSIC].BaseLots(), InpRoundLotsNearest) <= 0.0)
         return false;
      if(m_books[BOOK_PENDULUM].IsEnabled() &&
         m_market.NormalizeLot(m_books[BOOK_PENDULUM].BaseLots(), InpRoundLotsNearest) <= 0.0)
         return false;
      return true;
     }

   bool              CheckAccountWideRiskStops()
     {
      if(InpMinEquity > 0.0 && AccountEquity() <= InpMinEquity)
        {
         TriggerAllBooksRiskStop("account equity floor", InpCloseAllOnDDStop);
         return true;
        }
      if(InpMinMarginLevel > 0.0 && AccountMargin() > 0.0 &&
         (AccountEquity() / AccountMargin() * 100.0) <= InpMinMarginLevel)
        {
         TriggerAllBooksRiskStop("account margin level breach", true);
         return true;
        }
      if(InpMaxDrawdownPct <= 0.0)
         return false;

      double balance = AccountBalance();
      if(balance <= 0.0)
         return false;

      double floating = m_books[BOOK_CLASSIC].GetFloatingPL() + m_books[BOOK_PENDULUM].GetFloatingPL();
      double ddPct    = (InpDDMode == DD_EA_FLOATING)
                        ? MathMax(0.0, -floating / balance * 100.0)
                        : MathMax(0.0, (balance - AccountEquity()) / balance * 100.0);

      if(ddPct >= InpMaxDrawdownPct)
        {
         TriggerAllBooksRiskStop("account drawdown breach", InpCloseAllOnDDStop);
         return true;
        }
      return false;
     }

   void              TriggerAllBooksRiskStop(const string reason, const bool closeOrders)
     {
      for(int b = 0; b < BOOK_COUNT; b++)
         if(m_books[b].IsEnabled())
            m_books[b].TriggerRiskStop(reason, closeOrders);
     }

public:
   int               Init()
     {
      MathSrand((int)GetTickCount());
      int ownerToken = (int)(GetTickCount() % 100000000) + MathRand() + 1;

      int classicMagic  = 0;
      int pendulumMagic = 0;
      CPersistenceManager::ResolveMagics(classicMagic, pendulumMagic);

      m_exec.Init(&m_market, &m_logger);
      m_persist.InitNamespaces(classicMagic, pendulumMagic, ownerToken);

      m_books[BOOK_CLASSIC].Setup(BOOK_CLASSIC,   InpUseClassicEngine,  classicMagic,
                                  &m_market, &m_persist, &m_exec, &m_logger);
      m_books[BOOK_PENDULUM].Setup(BOOK_PENDULUM, InpUsePendulumEngine, pendulumMagic,
                                   &m_market, &m_persist, &m_exec, &m_logger);

      if(!m_books[BOOK_CLASSIC].IsEnabled() && !m_books[BOOK_PENDULUM].IsEnabled())
        {
         Print("HOKKY V12 init failed: Both Classic and Pendulum engines are disabled.");
         return INIT_PARAMETERS_INCORRECT;
        }

      if(!ValidateInputs())
        {
         Print("HOKKY V12 init failed: Invalid input parameters.");
         return INIT_PARAMETERS_INCORRECT;
        }

      if(InpCheckNettingAtInit && InpBlockOnNetting && m_books[BOOK_PENDULUM].IsEnabled())
        {
         bool isNetting = false;
#ifdef __MQL5__
         isNetting = (AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_NETTING);
#endif
         if(isNetting)
           {
            Print("HOKKY V12: Netting account detected at init. Disabling Pendulum engine.");
            m_books[BOOK_PENDULUM].SetEnabled(false);
           }
        }

      if(!m_persist.AcquireLeases())
        {
         Print("HOKKY V12 init failed: Another active instance holds the lease for this symbol/magic.");
         return INIT_FAILED;
        }

      for(int b = 0; b < BOOK_COUNT; b++)
         m_books[b].RefreshCache();

      int totalOwnOrders = m_books[BOOK_CLASSIC].CountOwnOrders() + m_books[BOOK_PENDULUM].CountOwnOrders();
      if(!m_persist.VerifyOrUpdateVersionStamp(totalOwnOrders))
        {
         for(int v = 0; v < BOOK_COUNT; v++)
            m_books[v].SetState(EA_VERSION_MISMATCH, "version mismatch");
         m_persist.ReleaseAllLeases();
         return INIT_FAILED;
        }

      for(int bLoad = 0; bLoad < BOOK_COUNT; bLoad++)
         m_books[bLoad].LoadState();

      if(InpPurgeStateOnInit)
        {
         if(totalOwnOrders > 0)
           {
            Print("HOKKY V12 init failed: Cannot purge persistent state while orders are open.");
            m_persist.ReleaseAllLeases();
            return INIT_PARAMETERS_INCORRECT;
           }
         for(int bPurge = 0; bPurge < BOOK_COUNT; bPurge++)
           {
            m_persist.PurgeBookState(bPurge);
            m_books[bPurge].LoadState();
           }
         m_persist.PurgeSharedDir();
        }

      for(int bCmd = 0; bCmd < BOOK_COUNT; bCmd++)
        {
         if(!m_books[bCmd].ApplyStateCommand())
           {
            m_persist.ReleaseAllLeases();
            return INIT_PARAMETERS_INCORRECT;
           }
        }

      m_market.Update(true);

      for(int bStart = 0; bStart < BOOK_COUNT; bStart++)
        {
         if(m_books[bStart].IsEnabled())
            m_books[bStart].RestoreOrCreateBasket();
         m_books[bStart].UpdateHistoryState(true);

         if(m_books[bStart].IsEquityStopLatched())
            m_books[bStart].SetState(EA_DD_LATCHED, "persistent latch");
         else
            if(!m_market.IsAtrValid())
               m_books[bStart].SetState(EA_WAIT_ATR, "waiting for ATR");
            else
               m_books[bStart].SetState(EA_RUNNING, "monitoring");
        }

      m_logger.Init();
      m_dashboard.Init(classicMagic);
      EventSetTimer(1);
      m_persist.UpdateHeartbeat();
      m_dashboard.Render(m_market, m_books[BOOK_CLASSIC], m_books[BOOK_PENDULUM], m_persist, true);

      Print("HOKKY V12 Clean initialized. Classic magic=", classicMagic, " Pendulum magic=", pendulumMagic);
      return INIT_SUCCEEDED;
     }

   void              Deinit()
     {
      EventKillTimer();
      m_logger.Close();
      m_persist.ReleaseAllLeases();
      m_dashboard.Cleanup();
     }

   void              OnTimerTick()
     {
      if(!m_persist.UpdateHeartbeat())
        {
         for(int k = 0; k < BOOK_COUNT; k++)
            m_books[k].SetState(EA_PROTECTION_FAULT, "lease lost");
         return;
        }
      m_persist.TouchVariables();
      m_logger.Flush(false);

      for(int b = 0; b < BOOK_COUNT; b++)
        {
         if(!m_books[b].IsEnabled())
            continue;
         ENUM_EA_STATE st = m_books[b].GetState();
         if(st == EA_CLOSE_SIDE_PENDING || st == EA_CLOSE_ALL_PENDING || st == EA_PROTECTION_FAULT)
            m_books[b].DriveCloseFSM();
         else
            m_books[b].CheckLatchRelease();
        }
      m_dashboard.Render(m_market, m_books[BOOK_CLASSIC], m_books[BOOK_PENDULUM], m_persist, false);
     }

   void              OnMarketTick()
     {
      if(!m_persist.UpdateHeartbeat())
        {
         for(int k = 0; k < BOOK_COUNT; k++)
            m_books[k].SetState(EA_PROTECTION_FAULT, "lease lost");
         return;
        }

      bool newAtrBar = m_market.Update(false);

      for(int bRef = 0; bRef < BOOK_COUNT; bRef++)
        {
         if(m_books[bRef].IsEnabled() &&
            (m_books[bRef].CountOwnOrders() > 0 || newAtrBar))
            m_books[bRef].RefreshCache();
        }

      if(CheckAccountWideRiskStops())
        {
         for(int bClose = 0; bClose < BOOK_COUNT; bClose++)
            if(m_books[bClose].IsEnabled())
               m_books[bClose].DriveCloseFSM();
         m_dashboard.Render(m_market, m_books[BOOK_CLASSIC], m_books[BOOK_PENDULUM], m_persist, false);
         return;
        }

      // Execute each book independently — a latched book NEVER starves its sibling engine!
      for(int b = 0; b < BOOK_COUNT; b++)
        {
         if(!m_books[b].IsEnabled())
            continue;
         double totLots     = m_books[BOOK_CLASSIC].GetTotalLots()  + m_books[BOOK_PENDULUM].GetTotalLots();
         double totNotional = m_books[BOOK_CLASSIC].GetNotional()   + m_books[BOOK_PENDULUM].GetNotional();
         m_books[b].OnBookTick(newAtrBar, totLots, totNotional);
        }

      m_dashboard.Render(m_market, m_books[BOOK_CLASSIC], m_books[BOOK_PENDULUM], m_persist, false);
     }
  };

//====================================================================
// 11. MQL4 GLOBAL ENTRY POINTS
//====================================================================
CHokkySupervisor g_app;

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
int OnInit()
  {
   return g_app.Init();
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   g_app.Deinit();
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void OnTick()
  {
   g_app.OnMarketTick();
  }

//+------------------------------------------------------------------+
//|                                                                  |
//+------------------------------------------------------------------+
void OnTimer()
  {
   g_app.OnTimerTick();
  }
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
