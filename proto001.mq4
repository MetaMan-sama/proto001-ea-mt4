//+------------------------------------------------------------------+
//| Expert Advisor Initialization                                   |
//+------------------------------------------------------------------+
#property strict

#define MAGICMA 123456 // Define unique magic number

input double RiskPercent = 1.0; // Risk percentage per trade
input int TakeProfitPips = 10;  // Take Profit in pips 
input int StopLossPips = 5;     // Stop Loss in pips
input int ATRMultiplier = 1;   // ATR multiplier for dynamic SL/TP
input int ATRPeriod = 14;      // ATR period

// EMA and Stochastic settings
input int FastEMAPeriod = 50;
input int SlowEMAPeriod = 100;
input int StochKPeriod = 14;
input int StochDPeriod = 3;
input int StochSlowing = 3;
input double OverboughtLevel = 80;
input double OversoldLevel = 20;

// Variables
int ticket;
double atrValue;
double lotSize;

//+------------------------------------------------------------------+
//| Expert Initialization Function                                  |
//+------------------------------------------------------------------+
int OnInit()
{
   Print("Expert Advisor initialized");
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Main Expert Function                                            |
//+------------------------------------------------------------------+
void OnTick()
{
   // Check for high volatility sessions
   if (!IsHighVolatility()) return;

   // Check news events
   if (IsNewsTime()) return;

   // Check higher timeframes
   if (!ConfirmTrend()) return;

   // Calculate ATR
   atrValue = iATR(NULL, PERIOD_CURRENT, ATRPeriod, 0);

   // Check trade conditions
   if (IsTradeConditionsPerfect())
   {
      if (TradeSignal("BUY"))
         OpenTrade(OP_BUY);
      else if (TradeSignal("SELL"))
         OpenTrade(OP_SELL);
   }
}

//+------------------------------------------------------------------+
//| Trade Conditions Check                                          |
//+------------------------------------------------------------------+
bool IsTradeConditionsPerfect()
{
   // Ensure conditions such as volatility, trend, and momentum align
   if (atrValue > MarketInfo(Symbol(), MODE_SPREAD) * 2) // Volatility check
   {
      double fastEMA = iMA(NULL, PERIOD_CURRENT, FastEMAPeriod, 0, MODE_EMA, PRICE_CLOSE, 0);
      double slowEMA = iMA(NULL, PERIOD_CURRENT, SlowEMAPeriod, 0, MODE_EMA, PRICE_CLOSE, 0);
      return (fastEMA != 0 && slowEMA != 0 && fastEMA > slowEMA); // Ensure non-flat market and EMA alignment
   }
   return false;
}

//+------------------------------------------------------------------+
//| Trade Signal Function                                           |
//+------------------------------------------------------------------+
bool TradeSignal(string signalType)
{
   double fastEMA = iMA(NULL, PERIOD_CURRENT, FastEMAPeriod, 0, MODE_EMA, PRICE_CLOSE, 0);
   double slowEMA = iMA(NULL, PERIOD_CURRENT, SlowEMAPeriod, 0, MODE_EMA, PRICE_CLOSE, 0);

   // Define Stochastic parameters
   int kPeriod = StochKPeriod;
   int dPeriod = StochDPeriod;
   int slowing = StochSlowing;

   // Corrected Stochastic Oscillator call
   double stochMain = iStochastic(NULL, PERIOD_CURRENT, kPeriod, dPeriod, slowing, MODE_SMA, 0, MODE_MAIN, 0);

   if (signalType == "BUY")
      return (fastEMA > slowEMA && stochMain < OversoldLevel);

   if (signalType == "SELL")
      return (fastEMA < slowEMA && stochMain > OverboughtLevel);

   return false;
}

//+------------------------------------------------------------------+
//| Open Trade Function                                             |
//+------------------------------------------------------------------+
void OpenTrade(int orderType)
{
   double price = 0.0, sl = 0.0, tp = 0.0;

   if (orderType == OP_BUY)
   {
      price = Ask;
      sl = price - atrValue * ATRMultiplier * Point;
      tp = price + atrValue * ATRMultiplier * Point * 2; // 1:2 Risk-Reward
   }
   else if (orderType == OP_SELL)
   {
      price = Bid;
      sl = price + atrValue * ATRMultiplier * Point;
      tp = price - atrValue * ATRMultiplier * Point * 2; // 1:2 Risk-Reward
   }

   lotSize = CalculateLotSize();

   // Check for existing positions to avoid overleveraging
   if (CountOpenPositions() >= 3) // Limit to 3 simultaneous trades
   {
      Print("Maximum trade limit reached");
      return;
   }

   ticket = OrderSend(Symbol(), orderType, lotSize, price, 3, sl, tp, "Scalping Strategy", MAGICMA, 0, clrGreen);
   if (ticket < 0)
      Print("Trade failed: ", GetLastError());
}

//+------------------------------------------------------------------+
//| Calculate Lot Size                                              |
//+------------------------------------------------------------------+
double CalculateLotSize()
{
   double accountRisk = AccountBalance() * (RiskPercent / 100.0);
   double pipValue = MarketInfo(Symbol(), MODE_TICKVALUE) / MarketInfo(Symbol(), MODE_TICKSIZE);
   return NormalizeDouble(accountRisk / (StopLossPips * pipValue), 2);
}

//+------------------------------------------------------------------+
//| Count Open Positions                                            |
//+------------------------------------------------------------------+
int CountOpenPositions()
{
   int count = 0;
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (OrderSelect(i, SELECT_BY_POS) && OrderSymbol() == Symbol() && OrderMagicNumber() == MAGICMA)
      {
         count++;
      }
   }
   return count;
}

//+------------------------------------------------------------------+
//| Is High Volatility Function                                     |
//+------------------------------------------------------------------+
bool IsHighVolatility()
{
   // Implement session checks (e.g., London/New York)
   int hour = TimeHour(TimeCurrent());
   return (hour >= 8 && hour <= 20); // Example range
}

//+------------------------------------------------------------------+
//| Is News Time Function                                           |
//+------------------------------------------------------------------+
bool IsNewsTime()
{
   // Placeholder for news checking logic
   return false; // Adjust based on your news API or indicator
}

//+------------------------------------------------------------------+
//| Confirm Trend Function                                          |
//+------------------------------------------------------------------+
bool ConfirmTrend()
{
   double higherTimeFrameEMA = iMA(NULL, PERIOD_M5, FastEMAPeriod, 0, MODE_EMA, PRICE_CLOSE, 0);
   double currentEMA = iMA(NULL, PERIOD_CURRENT, FastEMAPeriod, 0, MODE_EMA, PRICE_CLOSE, 0);
   return (currentEMA > higherTimeFrameEMA || currentEMA < higherTimeFrameEMA);
}

//+------------------------------------------------------------------+ 
//| Improved Risk Management - Trailing Stop Update                |
//+------------------------------------------------------------------+
void AdjustTrailingStop()
{
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (OrderSelect(i, SELECT_BY_POS) && OrderSymbol() == Symbol() && OrderMagicNumber() == MAGICMA)
      {
         double newSL = 0.0;
         if (OrderType() == OP_BUY)
            newSL = Bid - atrValue * ATRMultiplier * Point;
         else if (OrderType() == OP_SELL)
            newSL = Ask + atrValue * ATRMultiplier * Point;

         if ((OrderType() == OP_BUY && newSL > OrderStopLoss()) ||
             (OrderType() == OP_SELL && newSL < OrderStopLoss()))
         {
            if (!OrderModify(OrderTicket(), OrderOpenPrice(), newSL, OrderTakeProfit(), 0, clrYellow))
            {
               Print("OrderModify failed: ", GetLastError());
            }
         }
      }
   }
}