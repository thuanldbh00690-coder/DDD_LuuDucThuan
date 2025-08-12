-- ===================================================================
-- DATABASE CREATION
-- ===================================================================
-- Tạo Database mới nếu chưa tồn tại
IF NOT EXISTS (SELECT * FROM sys.databases WHERE name = 'StoreX_Compact_DB')
BEGIN
    CREATE DATABASE StoreX_Compact_DB;
END
GO

-- Sử dụng Database vừa tạo
USE StoreX_Compact_DB;
GO

-- ===================================================================
-- TABLE CREATION (6 Bảng)
-- ===================================================================

-- 1. Bảng Roles (Vai trò / Quyền hạn)
-- Mục đích: Phân quyền cho nhân viên (Admin, Sales, Warehouse).
CREATE TABLE Roles (
    RoleID INT PRIMARY KEY IDENTITY(1,1),
    RoleName NVARCHAR(50) NOT NULL UNIQUE,
    Description NVARCHAR(255)
);
GO

-- 2. Bảng Employees (Nhân viên)
-- Mục đích: Lưu thông tin nhân viên, tài khoản đăng nhập và vai trò.
CREATE TABLE Employees (
    EmployeeID INT PRIMARY KEY IDENTITY(1,1),
    EmployeeCode NVARCHAR(20) NOT NULL UNIQUE,
    FullName NVARCHAR(100) NOT NULL,
    Username NVARCHAR(50) NOT NULL UNIQUE,
    PasswordHash NVARCHAR(MAX) NOT NULL, -- Sẽ lưu mật khẩu đã mã hóa từ C#
    RoleID INT NOT NULL,
    IsActive BIT NOT NULL DEFAULT 1,
    
    CONSTRAINT FK_Employees_Roles FOREIGN KEY (RoleID) REFERENCES Roles(RoleID)
);
GO

-- 3. Bảng Customers (Khách hàng)
-- Mục đích: Quản lý thông tin khách hàng thân thiết.
CREATE TABLE Customers (
    CustomerID INT PRIMARY KEY IDENTITY(1,1),
    FullName NVARCHAR(100) NOT NULL,
    PhoneNumber NVARCHAR(20) UNIQUE,
    Address NVARCHAR(255),
    CreatedAt DATETIME NOT NULL DEFAULT GETDATE()
);
GO

-- 4. Bảng Products (Sản phẩm)
-- Mục đích: Quản lý thông tin, giá cả và số lượng tồn kho của sản phẩm.
CREATE TABLE Products (
    ProductID INT PRIMARY KEY IDENTITY(1,1),
    ProductCode NVARCHAR(50) NOT NULL UNIQUE,
    ProductName NVARCHAR(255) NOT NULL,
    Description NVARCHAR(MAX),
    ImportPrice DECIMAL(18, 2) NOT NULL CHECK (ImportPrice >= 0), -- Giá nhập để tính lợi nhuận
    SellingPrice DECIMAL(18, 2) NOT NULL CHECK (SellingPrice >= 0), -- Giá bán
    InventoryQuantity INT NOT NULL DEFAULT 0 CHECK (InventoryQuantity >= 0),
    ProductImage NVARCHAR(MAX), -- Lưu URL hoặc tên file ảnh
    IsActive BIT NOT NULL DEFAULT 1
);
GO

-- 5. Bảng Orders (Đơn hàng / Hóa đơn)
-- Mục đích: Lưu thông tin chính của một giao dịch bán hàng.
CREATE TABLE Orders (
    OrderID INT PRIMARY KEY IDENTITY(1,1),
    OrderDate DATETIME NOT NULL DEFAULT GETDATE(),
    CustomerID INT, -- Có thể NULL nếu là khách vãng lai
    EmployeeID INT NOT NULL,
    TotalAmount DECIMAL(18, 2) NOT NULL,
    
    CONSTRAINT FK_Orders_Customers FOREIGN KEY (CustomerID) REFERENCES Customers(CustomerID),
    CONSTRAINT FK_Orders_Employees FOREIGN KEY (EmployeeID) REFERENCES Employees(EmployeeID)
);
GO

-- 6. Bảng OrderDetails (Chi tiết đơn hàng)
-- Mục đích: Bảng trung gian, lưu các sản phẩm được bán trong một đơn hàng.
CREATE TABLE OrderDetails (
    OrderDetailID INT PRIMARY KEY IDENTITY(1,1),
    OrderID INT NOT NULL,
    ProductID INT NOT NULL,
    Quantity INT NOT NULL CHECK (Quantity > 0),
    UnitPrice DECIMAL(18, 2) NOT NULL, -- Giá bán của 1 sản phẩm tại thời điểm giao dịch
    
    CONSTRAINT FK_OrderDetails_Orders FOREIGN KEY (OrderID) REFERENCES Orders(OrderID) ON DELETE CASCADE, -- Nếu xóa Order, các chi tiết cũng bị xóa theo
    CONSTRAINT FK_OrderDetails_Products FOREIGN KEY (ProductID) REFERENCES Products(ProductID)
);
GO

-- ===================================================================
-- TRIGGERS
-- ===================================================================

-- Trigger tự động cập nhật số lượng tồn kho khi có một giao dịch mới
CREATE TRIGGER trg_UpdateInventoryOnSale
ON OrderDetails
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    UPDATE p
    SET p.InventoryQuantity = p.InventoryQuantity - i.Quantity
    FROM Products p
    JOIN inserted i ON p.ProductID = i.ProductID;
END
GO

-- Trigger tự động cập nhật tổng tiền của đơn hàng khi có thay đổi trong chi tiết đơn hàng
CREATE TRIGGER trg_UpdateOrderTotal
ON OrderDetails
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @AffectedOrderID INT;

    -- Lấy OrderID từ bảng inserted hoặc deleted
    IF EXISTS (SELECT 1 FROM inserted)
        SELECT @AffectedOrderID = OrderID FROM inserted;
    ELSE
        SELECT @AffectedOrderID = OrderID FROM deleted;
    
    -- Tính toán lại tổng tiền
    DECLARE @NewTotal DECIMAL(18, 2);
    SELECT @NewTotal = ISNULL(SUM(Quantity * UnitPrice), 0)
    FROM OrderDetails
    WHERE OrderID = @AffectedOrderID;

    -- Cập nhật vào bảng Orders
    UPDATE Orders
    SET TotalAmount = @NewTotal
    WHERE OrderID = @AffectedOrderID;
END
GO


-- ===================================================================
-- SAMPLE DATA INSERTION (Dữ liệu mẫu)
-- ===================================================================

-- Chèn vai trò
INSERT INTO Roles (RoleName, Description) VALUES
('Admin', 'Toàn quyền quản trị hệ thống'),
('Sales', 'Nhân viên bán hàng, tạo đơn hàng'),
('Warehouse', 'Nhân viên kho, quản lý sản phẩm');
GO

-- Chèn nhân viên (PasswordHash là giá trị giả định)
INSERT INTO Employees (EmployeeCode, FullName, Username, PasswordHash, RoleID) VALUES
('ADMIN01', N'Vũ Quản Trị', 'admin', 'AQAAAAEAACcQAAAAEC...example...', 1),
('SALES01', N'Trần Thị Bán Hàng', 'sales01', 'AQAAAAEAACcQAAAAEC...example...', 2),
('WARE01', N'Lê Văn Kho', 'kho01', 'AQAAAAEAACcQAAAAEC...example...', 3);
GO

-- Chèn sản phẩm
INSERT INTO Products (ProductCode, ProductName, Description, ImportPrice, SellingPrice, InventoryQuantity) VALUES
('LP001', N'Laptop ThinkPad T14', 'Laptop cho doanh nhân', 18000000, 22000000, 50),
('MS001', N'Chuột Logitech M331', 'Chuột không dây, siêu êm', 350000, 490000, 200),
('KB001', N'Bàn phím cơ Keychron K2', 'Bàn phím cơ không dây', 1900000, 2300000, 100);
GO

-- Chèn khách hàng
INSERT INTO Customers (FullName, PhoneNumber, Address) VALUES
(N'Nguyễn Văn An', '0909123456', '123 Đường ABC, Quận 1, TPHCM'),
(N'Lê Thị Bình', '0988777666', '456 Đường XYZ, Quận 3, TPHCM');
GO

-- ==========================================================
-- PHẦN ĐÃ SỬA LỖI: TẠO ĐƠN HÀNG MẪU TRONG CÙNG MỘT BATCH
-- ==========================================================
-- Tạo một đơn hàng mẫu để kiểm tra
-- Giả sử nhân viên 'sales01' (EmployeeID=2) bán cho khách 'Nguyễn Văn An' (CustomerID=1)

-- Bắt đầu một lô lệnh mới ở đây
BEGIN
    -- Khai báo biến
    DECLARE @NewOrderID INT;

    -- Thêm vào bảng Orders
    INSERT INTO Orders (CustomerID, EmployeeID, TotalAmount) VALUES (1, 2, 0);

    -- Lấy ID vừa tạo và gán vào biến
    SET @NewOrderID = SCOPE_IDENTITY();

    -- Thêm chi tiết cho đơn hàng đó, sử dụng biến vừa gán
    INSERT INTO OrderDetails(OrderID, ProductID, Quantity, UnitPrice) VALUES
    (@NewOrderID, 1, 1, 22000000), -- Bán 1 laptop ThinkPad
    (@NewOrderID, 2, 2, 490000);   -- Bán 2 chuột Logitech

    -- In ra thông báo để biết ID đơn hàng mới là gì
    PRINT 'Đã tạo đơn hàng mẫu thành công với OrderID: ' + CAST(@NewOrderID AS VARCHAR);

    -- Kiểm tra kết quả, sử dụng biến vừa gán
    PRINT '--- Chi tiết đơn hàng mới: ---';
    SELECT * FROM Orders WHERE OrderID = @NewOrderID;

    PRINT '--- Các sản phẩm trong đơn hàng mới: ---';
    SELECT * FROM OrderDetails WHERE OrderID = @NewOrderID;

    PRINT '--- Tồn kho sản phẩm sau khi bán: ---';
    SELECT ProductID, ProductName, InventoryQuantity FROM Products WHERE ProductID IN (1,2);
END
GO -- Kết thúc lô lệnh

UPDATE Employees
SET PasswordHash = '$2a$11$eDnFH5Fs0ML/uro.2tzh2eW2FsKLxqBZU3oF.CNTWPRj9wAn1m8cq'
WHERE Username IN ('admin', 'sales01', 'kho01');

SELECT * FROM Customers
ALTER TABLE Customers
ADD IsActive BIT NOT NULL DEFAULT 1;
GO
SELECT CustomerID, FullName FROM Customers WHERE IsActive = 1 ORDER BY FullName

SELECT COUNT(*) FROM Roles;
SELECT COUNT(*) FROM Employees;
SELECT COUNT(*) FROM Products;
SELECT COUNT(*) FROM Customers;