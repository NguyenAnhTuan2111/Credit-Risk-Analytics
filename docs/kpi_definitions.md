# KPI: Portfolio & Repayment

Nguồn: SQL Server `CreditRiskAnalytics`, dữ liệu UCI TWD; reporting_month là ngày đầu tháng đại diện kỳ, không phải ngày giao dịch. Bảng outcome không được dùng. Kết quả là mô tả dữ liệu lịch sử, không phải kết luận về khách hàng hiện tại.

| View / KPI | Grain | Công thức và giới hạn |
|---|---|---|
| `vw_customer_credit_snapshot` | khách hàng | Chọn một dòng kỳ mới nhất bằng `ROW_NUMBER`; khách hàng không có fact vẫn được giữ, limit NULL. Dữ liệu hiện tại có limit giống nhau ở cả sáu kỳ; kiểm tra trong validation. Đây là limit snapshot của nguồn, không xác nhận hạn mức thực tế tại từng tháng. |
| `vw_portfolio_snapshot` | toàn danh mục snapshot | `total_customers = COUNT(*)` dimension; `total_credit_limit = SUM` một limit mỗi khách hàng; `average_credit_limit = AVG` các limit không NULL. `customers_with_credit_limit` cho mẫu số. Không cộng limit qua tháng. |
| `vw_credit_limit_distribution` | nhóm limit snapshot | Số khách hàng, tổng và trung bình limit theo các khoảng TWD: âm, 0, (0, 50.000], (50.000, 100.000], (100.000, 200.000], (200.000, 500.000], >500.000, và Unknown. Ranh giới là lựa chọn trình bày, không phải phân khúc rủi ro. Chỉ nhóm có dữ liệu được trả về. |
| `vw_monthly_customer_metrics` | khách hàng-tháng | `bill_to_limit_ratio = bill_amount / credit_limit` với limit > 0; ngược lại NULL. Phân nhóm âm, 0, (0%,30%], (30%,60%], (60%,90%], (90%,100%], >100%, và undefined nếu limit <= 0. Phân nhóm bằng so sánh chính xác trước phép chia. Đây là proxy, không khẳng định utilization thực tế; bill âm được giữ. |
| `vw_monthly_bill_to_limit_distribution` | tháng và nhóm ratio | Số customer-month trong mỗi nhóm; mỗi khách hàng chỉ thuộc một nhóm trong mỗi tháng. Chỉ nhóm có dữ liệu được trả về. |
| `vw_monthly_payment_distribution` | tháng và nhóm payment | Số customer-month theo payment âm, 0, (0,1.000], (1.000,5.000], (5.000,10.000], (10.000,50.000], >50.000 TWD. Các ngưỡng do dự án chọn để mô tả phân bố, không phải quy tắc nghiệp vụ; chỉ nhóm có dữ liệu được trả về. |
| `vw_monthly_portfolio_repayment` | tháng | SUM và AVG bill/payment, số khách hàng có payment 0, và `zero_payment_share = số payment 0 / số customer-month`. Trung bình gồm cả giá trị 0 và bill âm. `aggregate_payment_to_bill_ratio = SUM(payment) / SUM(bill)`; NULL khi tổng bill = 0, có thể âm hoặc lớn hơn 1. Không diễn giải là tỷ lệ thu hồi hay tỷ lệ thanh toán của hóa đơn cùng kỳ. |
| `payment_change_from_previous_month` | tháng | Tổng payment tháng hiện tại trừ tháng trước theo `LAG`; tháng đầu NULL. Chênh lệch tuyệt đối, không phải tỷ lệ tăng trưởng hay dự báo. |

Các tỷ lệ là số thập phân dạng phần (0,2 nghĩa là 20%), không phải phần trăm. SQL Server áp dụng precision/scale cố định cho phép chia DECIMAL; không làm tròn từng dòng trước khi tổng hợp. Không cộng các tỷ lệ hoặc trung bình nhóm để có KPI toàn danh mục: tính lại từ tử số và mẫu số. Không cộng snapshot limit qua các tháng. `raw_repayment_status` không được diễn giải hay sử dụng trong KPI này. Kết quả kiểm tra tổng hợp nằm trong `reports/validation_summary.md`.
