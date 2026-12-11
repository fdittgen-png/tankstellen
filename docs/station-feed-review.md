# Station data review

Scope is the app's provider adapters, country flags and fixtures. A field in a fixture does not establish current coverage at every forecourt.

| Enabled country | Evidence already available and display decision |
| --- | --- |
| Germany | Map single-grade quotes to the requested fuel. Keep missing grades unavailable. Opening hours come from the detail call. |
| United Kingdom | Use effective Fuel Finder prices and reported facility codes. CMA rows without hours or availability remain unknown. |
| France | Reuse the published price instant, hours, services and amenities. |
| Austria | Preserve E-Control open flag and weekly hours. A missing flag stays unknown. |
| Spain | Preserve the parsed weekly schedule. A schedule is independent of price age. |
| Italy | Show MIMIT price time and reported fuel grades. Avoid deriving E10 from petrol. |
| Denmark | Use the supplier price timestamp where available. |
| Argentina | Prefer the parsed update instant to abbreviated display text. |
| Portugal | Preserve opening hours and price timestamp separately. |
| Slovenia | Keep provider hours text where no structured schedule exists. |
| Mexico | Retain CRE coordinates and reported grades. No verified current opening signal added. |
| Luxembourg | Preserve the provider price date. Avoid inferring individual station services from national pricing. |
| Greece | Prefer the provider timestamp when present. A station-level date does not guarantee simultaneous grade updates. |

Australia, South Korea, Chile and Romania are marked unverified in country configuration and remain gated. No launch requests were added. The UK opening-times object needs a representative live response before mapping day and holiday exceptions. The UK station-level timestamp is the oldest effective price among available grades and is withheld if any lack a reliable instant. Prices without a time zone do not establish an instant.

Provider references include [Tankerkönig](https://creativecommons.tankerkoenig.de/) and [UK Fuel Finder](https://www.gov.uk/government/collections/fuel-finder).
