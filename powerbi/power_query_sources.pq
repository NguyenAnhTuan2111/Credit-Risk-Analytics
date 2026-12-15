// Power Query Advanced Editor: create one blank query per block below.
// Rename each query exactly as specified. For every query use Import and Windows authentication.
// Customer
let Source = Sql.Database("localhost", "CreditRiskAnalytics"), Data = Source{[Schema="dbo",Item="vw_pbi_customer"]}[Data] in Data

// Month
let Source = Sql.Database("localhost", "CreditRiskAnalytics"), Data = Source{[Schema="dbo",Item="dim_month"]}[Data] in Data

// Monthly
let Source = Sql.Database("localhost", "CreditRiskAnalytics"), Data = Source{[Schema="dbo",Item="vw_pbi_monthly"]}[Data] in Data

// Outcome
let Source = Sql.Database("localhost", "CreditRiskAnalytics"), Data = Source{[Schema="dbo",Item="fact_payment_outcome"]}[Data] in Data

// Warnings
let Source = Sql.Database("localhost", "CreditRiskAnalytics"), Data = Source{[Schema="dbo",Item="vw_pbi_warning_detail"]}[Data] in Data

// Transition
let Source = Sql.Database("localhost", "CreditRiskAnalytics"), Data = Source{[Schema="dbo",Item="vw_pbi_transitions"]}[Data] in Data

// Month Pair
let Source = Sql.Database("localhost", "CreditRiskAnalytics"), Data = Source{[Schema="dbo",Item="vw_pbi_month_pair"]}[Data] in Data

// PAY From
let Source = Sql.Database("localhost", "CreditRiskAnalytics"), Data = Source{[Schema="dbo",Item="vw_pbi_pay_code"]}[Data] in Data

// PAY To
let Source = Sql.Database("localhost", "CreditRiskAnalytics"), Data = Source{[Schema="dbo",Item="vw_pbi_pay_code"]}[Data] in Data

// Indicator
let Source = Sql.Database("localhost", "CreditRiskAnalytics"), Data = Source{[Schema="dbo",Item="vw_pbi_warning_detail"]}[Data], Indicators = Table.Distinct(Table.SelectColumns(Data,{"indicator"})) in Indicators
