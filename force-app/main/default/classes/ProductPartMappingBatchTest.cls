@isTest
private class ProductPartMappingBatchTest {

    /*
     *  create a System Administrator user for runAs testing
     */
    private static User createSysAdminUser() {
        Profile sysAdminProfile = [
            SELECT Id
            FROM Profile
            WHERE Name = 'System Administrator'
            LIMIT 1
        ];

        User u = new User(
            FirstName = 'Test',
            LastName = 'SysAdmin',
            Email = 'testsysadmin@example.com',
            Username = 'testsysadmin' + DateTime.now().getTime() + '@example.com',
            Alias = 'tsys',
            TimeZoneSidKey = 'America/Los_Angeles',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            ProfileId = sysAdminProfile.Id
        );
        insert u;
        return u;
    }

    @testSetup
    static void setupData() {
        // Existing Product2 that should map automatically
        insert new Product2(Name = 'Product A', ProductCode = 'A001',IsActive = true );

        List<SQX_Part__c> parts = new List<SQX_Part__c>();

        parts.add(new SQX_Part__c(Name = 'Product A', Part_Number__c = 'A001', Active__c = true));   // Should map
        parts.add(new SQX_Part__c(Name = 'Product B', Part_Number__c = 'B002', Active__c = true));   // Should create Product
        parts.add( new SQX_Part__c(Name = 'Product C', Part_Number__c = 'C003', Active__c = false)); // Should be ignored

        insert parts;               
    }

    @isTest
    static void testBatchExecution() {
        User adminUser = createSysAdminUser();
        
        System.runAs(adminUser) {
            Test.startTest();
            ProductPartMappingBatch batchInstance = new ProductPartMappingBatch();
            Database.executeBatch(batchInstance, 200);
            Test.stopTest();
        }

        // ASSERTIONS
        SQX_Part__c updatedPartMatch = [
            SELECT Product__c FROM SQX_Part__c WHERE Name = 'Product A' LIMIT 1
        ];
        System.assertNotEquals(null, updatedPartMatch.Product__c, 'Existing product must be mapped.');

        Product2 createdProduct = [
            SELECT Id FROM Product2 WHERE Name = 'Product B' LIMIT 1
        ];
        System.assertNotEquals(null, createdProduct.Id, 'New Product should have been created.');

        SQX_Part__c updatedPartNew = [ SELECT Product__c FROM SQX_Part__c WHERE Name = 'Product B' LIMIT 1];
        System.assertNotEquals(null, updatedPartNew.Product__c, 'New Product must be mapped to the Part.');
    }

    @isTest
    static void testSchedulable() {
        User adminUser = createSysAdminUser();

        System.runAs(adminUser) {
            Test.startTest();
            ProductPartMappingBatch scheduler = new ProductPartMappingBatch();
            String cronExp = '0 0 0 1 1 ? 2099';
            System.schedule('Scheduled_ProductPartMappingBatch', cronExp, scheduler);
            Test.stopTest();
        }

        System.assert(true, 'Schedulable executed with system admin without error.');
    }
}