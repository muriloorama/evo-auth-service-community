# == Schema Information
#
# Table name: accounts
#
#  id                :uuid             not null, primary key
#  number            :integer          not null
#  name              :string           not null
#  slug              :string           not null
#  domain            :string
#  support_email     :string
#  locale            :string           default("en"), not null
#  status            :string           default("active"), not null
#  features          :jsonb            default({}),     not null
#  settings          :jsonb            default({}),     not null
#  custom_attributes :jsonb            default({}),     not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#

class Account < ApplicationRecord
  SLUG_FORMAT = /\A[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\z/
  STATUSES = %w[active suspended archived].freeze

  validates :name, presence: true, length: { maximum: 255 }
  validates :slug, presence: true, uniqueness: true, format: { with: SLUG_FORMAT }, length: { maximum: 63 }
  validates :status, inclusion: { in: STATUSES }
  validates :number, presence: true, uniqueness: true, numericality: { only_integer: true, greater_than: 0 }

  has_many :user_roles, dependent: :destroy
  has_many :users, through: :user_roles

  scope :active, -> { where(status: 'active') }

  before_validation :generate_slug, on: :create

  def active?
    status == 'active'
  end

  def suspended?
    status == 'suspended'
  end

  # Legacy hash format preserved for callsites still consuming RuntimeConfig.account
  # during the multi-account migration. Once all callers use Account directly this
  # can be removed.
  def to_legacy_hash
    {
      'id'                => id,
      'number'            => number,
      'name'              => name,
      'domain'            => domain,
      'support_email'     => support_email,
      'locale'            => locale,
      'status'            => status,
      'features'          => features,
      'settings'          => settings,
      'custom_attributes' => custom_attributes
    }
  end

  private

  def generate_slug
    return if slug.present? || name.blank?

    base = name.parameterize.presence || SecureRandom.hex(4)
    base = base.first(50)
    candidate = base
    counter = 1
    while self.class.where(slug: candidate).exists?
      counter += 1
      candidate = "#{base}-#{counter}"
    end
    self.slug = candidate
  end
end
