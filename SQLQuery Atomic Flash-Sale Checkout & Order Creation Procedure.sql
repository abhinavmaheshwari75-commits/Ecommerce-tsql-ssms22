CREATE PROCEDURE usp_PlaceFlashSaleOrder
    @CustomerID INT,
    @ProductID INT,
    @Quantity INT,
    @NewOrderID INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    IF @Quantity <= 0
        THROW 51001, 'Order quantity must be greater than zero.', 1;

    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @UnitPrice DECIMAL(12,2), @AvailableStock INT;

        SELECT
            @UnitPrice = UnitPrice,
            @AvailableStock = CurrentStock
        FROM Products WITH (UPDLOCK, ROWLOCK)
        WHERE ProductID = @ProductID AND IsActive = 1;

        IF @UnitPrice IS NULL
            THROW 51002, 'Product not found or inactive.', 1;

        IF @AvailableStock < @Quantity
            THROW 51003, 'Insufficient flash-sale stock available.', 1;

        UPDATE Products
        SET CurrentStock = CurrentStock - @Quantity,
            ModifiedAt = SYSUTCDATETIME()
        WHERE ProductID = @ProductID;

        INSERT INTO Orders (CustomerID, OrderDate, OrderStatus, NetAmount)
        VALUES (@CustomerID, SYSUTCDATETIME(), 'Paid', @UnitPrice * @Quantity);

        SET @NewOrderID = SCOPE_IDENTITY();

        INSERT INTO OrderItems (OrderID, ProductID, Quantity, UnitPrice)
        VALUES (@NewOrderID, @ProductID, @Quantity, @UnitPrice);

        INSERT INTO InventoryLedger (ProductID, ReferenceOrderID, ChangeQty, MovementType, CreatedAt)
        VALUES (@ProductID, @NewOrderID, -@Quantity, 'FlashSaleDeduction', SYSUTCDATETIME());

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO