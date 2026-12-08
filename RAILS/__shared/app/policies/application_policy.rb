# frozen_string_literal: true

class ApplicationPolicy
  attr_reader :user, :record

  def initialize(user, record)
    @user = user
    @record = record
  end

  def index?
    false
  end

  def show?
    false
  end

  def create?
    false
  end

  def new?
    create?
  end

  def update?
    false
  end

  def edit?
    update?
  end

  def destroy?
    false
  end

  class Scope
    attr_reader :user, :scope

    def initialize(user, scope)
      @user = user
      @scope = scope
    end

    def resolve
      scope.all
    end
  end

  private

  # By foreign key where the record has one, so a record found by id is not
  # lazily loaded under strict loading; a guest never owns an ownerless record.
  def owner?
    return record.owned_by?(user) if record.respond_to?(:owned_by?)

    user.present? && record.respond_to?(:user) && record.user == user
  end
end
