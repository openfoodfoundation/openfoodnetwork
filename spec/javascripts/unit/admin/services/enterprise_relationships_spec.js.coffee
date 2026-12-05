describe "enterprise relationships", ->
  EnterpriseRelationships = null
  enterprise_relationships = null
  $httpBackend = null

  beforeEach ->
    enterprise_relationships = []
    module "ofn.admin"
    module ($provide) ->
      $provide.value "enterprise_relationships", enterprise_relationships
      null

  beforeEach inject (_EnterpriseRelationships_, _$httpBackend_) ->
    EnterpriseRelationships = _EnterpriseRelationships_
    $httpBackend = _$httpBackend_

  afterEach ->
    $httpBackend.verifyNoOutstandingExpectation()
    $httpBackend.verifyNoOutstandingRequest()

  it "presents permission names", ->
    expect(EnterpriseRelationships.permission_presentation("add_to_order_cycle")).toEqual "add to order cycle"
    expect(EnterpriseRelationships.permission_presentation("manage_products")).toEqual "manage products"
    expect(EnterpriseRelationships.permission_presentation("edit_profile")).toEqual "edit profile"
    expect(EnterpriseRelationships.permission_presentation("create_variant_overrides")).toEqual "add products to inventory"
    expect(EnterpriseRelationships.permission_presentation("create_linked_variants")).toEqual "create linked variants [BETA]"

  describe "create", ->
    it "adds a new relationship to the top of the list", ->
      relationship = { id: 1, parent_id: 10, child_id: 20, permissions: [{name: "manage_products"}] }
      $httpBackend.expectPOST('/admin/enterprise_relationships',
        enterprise_relationship: { parent_id: 10, child_id: 20, permissions_list: ["manage_products"] }
      ).respond 200, relationship

      EnterpriseRelationships.create(10, 20, manage_products: true, edit_profile: false)
      $httpBackend.flush()

      expect(enterprise_relationships).toEqual [relationship]
      expect(EnterpriseRelationships.create_errors).toEqual ""

    it "updates an existing relationship instead of adding a duplicate", ->
      existing = { id: 1, parent_id: 10, child_id: 20, permissions: [{name: "add_to_order_cycle"}] }
      enterprise_relationships.push(existing)
      updated = { id: 1, parent_id: 10, child_id: 20, permissions: [
        {name: "add_to_order_cycle"}
        {name: "manage_products"}
      ] }
      $httpBackend.expectPOST('/admin/enterprise_relationships',
        enterprise_relationship: { parent_id: 10, child_id: 20, permissions_list: ["manage_products"] }
      ).respond 200, updated

      EnterpriseRelationships.create(10, 20, manage_products: true)
      $httpBackend.flush()

      expect(enterprise_relationships.length).toEqual 1
      expect(enterprise_relationships[0].permissions).toEqual updated.permissions
      expect(EnterpriseRelationships.create_errors).toEqual ""

    it "stores the error message when the request fails", ->
      $httpBackend.expectPOST('/admin/enterprise_relationships',
        enterprise_relationship: { parent_id: 10, child_id: 20, permissions_list: [] }
      ).respond 400, { errors: "You must select at least one permission." }

      EnterpriseRelationships.create(10, 20, {})
      $httpBackend.flush()

      expect(EnterpriseRelationships.create_errors).toEqual "You must select at least one permission."
