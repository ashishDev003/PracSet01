/**
 * =======================================================================================================
 * Class Name      : ProductPartMappingBatch
 * Description     : Batch & Schedulable job that maps SQX_Part__c records to Product2.
 *                    - Finds active Parts that do not have a mapped Product__c value.
 *                    - If Product2 already exists (matched by Name + Part Number), links it to the Part.
 *                    - If Product2 does not exist, creates it, then maps it to the Part.
 *
 * Author          : Ashish
 * Created Date    : 27 Nov 2025
 *
 * =======================================================================================================
 */

public with sharing class ProductPartMappingBatch implements Database.Batchable<sObject>, Schedulable {

    private static final string CUSTOM_PERMISSION = 'PartProductMappingPermission';

    /**
     * Start method — get records to be processed by the batch.
     * @param bc Batchable context
     * @return QueryLocator containing SQX_Part__c records without mapped Product__c
     */
    public Database.QueryLocator start(Database.BatchableContext bc) {
        String query = 'SELECT Id, Name, Part_Number__c FROM SQX_Part__c WHERE Active__c = true AND Product__c = null';
        return Database.getQueryLocator(query);
    }

    /**
     * Execute method — executed for each batch chunk.
     * Handles mapping of existing Product2 records OR creation of new ones where required.
     * @param bc Batchable context
     * @param parts List of SQX_Part__c records passed in current batch scope
     */
    public void execute(Database.BatchableContext bc, List<SQX_Part__c> parts) {
        Boolean hasPermission = FeatureManagement.checkPermission(CUSTOM_PERMISSION);
        if(hasPermission){
            try {
                Set<String> productNames = new Set<String>();
                Set<String> productCodes = new Set<String>();
                Map<String, Product2> productMap = new Map<String, Product2>();
                Map<String, SQX_Part__c> partMap = new Map<String, SQX_Part__c>();
                List<SQX_Part__c> partsToUpdate = new List<SQX_Part__c>();
                List<Product2> productsToInsert = new List<Product2>();

                // Collect names and part numbers from received parts
                for (SQX_Part__c part : parts) {
                    productNames.add(part.Name);
                    productCodes.add(part.Part_Number__c);
                }

                // Query existing Products matching the collected names and part numbers
                for (Product2 product : [
                    SELECT Id, Name, ProductCode, IsActive
                    FROM Product2
                    WHERE Name IN :productNames AND ProductCode IN :productCodes
                ]) {
                    String key = product.Name + '_' + product.ProductCode;
                    productMap.put(key, product);
                }

                // Build mapping - create or link Products
                for (SQX_Part__c part : parts) {
                    String key = part.Name + '_' + part.Part_Number__c;

                    if (productMap.containsKey(key)) {
                        // Product exists → link Part to Product
                        Product2 prod = productMap.get(key);
                        part.Product__c = prod.Id;
                        partsToUpdate.add(part);
                    } else {
                        // Product does not exist → mark for creation
                        partMap.put(key, part);
                        Product2 newProduct = new Product2(
                            Name = part.Name,
                            ProductCode = part.Part_Number__c,
                            IsActive = true
                        );
                        productsToInsert.add(newProduct);
                    }
                }

                // Insert newly-created Product2 records
                if (!productsToInsert.isEmpty() && Schema.sObjectType.Product2.isCreateable()) {
                    insert productsToInsert;
                }

                // Map the newly created Products to their corresponding Parts
                for (Product2 product : productsToInsert) {
                    String key = product.Name + '_' + product.ProductCode;
                    if (partMap.containsKey(key)) {
                        SQX_Part__c part = partMap.get(key);
                        part.Product__c = product.Id;
                        partsToUpdate.add(part);
                    }
                }

                // Update Parts with mapped Product__c
                if (!partsToUpdate.isEmpty() && Schema.sObjectType.SQX_Part__c.isUpdateable()) {
                    update partsToUpdate;
                }
            }
            catch (Exception e) {
                // Error Logging
                System.debug('Error: ' + e.getMessage());
            }
        }
    }

    /**
     * Finish method — executed after batch completion
     * @param bc Batchable context
     */
    public void finish(Database.BatchableContext bc) {
        System.debug('Batch Job Completed');
    }

    /**
     * Schedulable execute method — schedules batch execution
     * @param SC Schedulable context
     */
    public void execute(SchedulableContext sc) {
        Boolean hasPermission = FeatureManagement.checkPermission(CUSTOM_PERMISSION);
        if(hasPermission){
            ProductPartMappingBatch objClass = new ProductPartMappingBatch();
            Database.executeBatch(objClass, 200);
        }
        
    }
}