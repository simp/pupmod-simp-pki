require 'spec_helper'

shared_examples_for 'pki true' do
  it { is_expected.to compile.with_all_deps }
  it { is_expected.to create_file('/etc/pki/simp_apps').with_purge(true) }
  it { is_expected.to create_file('/etc/pki/simp_apps/foo') }
  it { is_expected.to create_file('/etc/pki/simp_apps/foo/x509') }
  it { is_expected.to create_file('/etc/pki/simp_apps/foo/x509/public').with(source: '/etc/pki/simp/x509/public') }
  it { is_expected.to create_file('/etc/pki/simp_apps/foo/x509/private').with(source: '/etc/pki/simp/x509/private') }
  it { is_expected.to create_file('/etc/pki/simp_apps/foo/x509/cacerts').with(source: '/etc/pki/simp/x509/cacerts') }
  it { is_expected.not_to create_file('/etc/pki/simp_apps/foo/pki') }
  it { is_expected.to create_file('/etc/pki/simp_apps/foo/x509/public').without_purge }
  it { is_expected.to create_file('/etc/pki/simp_apps/foo/x509/private').without_purge }
end

describe 'pki::copy' do
  context 'supported operating systems' do
    on_supported_os.each do |os, os_facts|
      let(:facts) { os_facts }
      context "on #{os}" do
        let(:title) { 'foo' }

        context 'with pki => false and specified destination' do
          let(:params) { { pki: false, destination: '/bar/baz' } }

          it { is_expected.to compile.with_all_deps }
          it { is_expected.not_to create_notify('pki_copy_foo') }
          it { is_expected.to create_file('/etc/pki/simp_apps').with_purge(true) }
          it { is_expected.not_to contain_class('pki') }
          it { is_expected.to create_file('/bar/baz/pki') }
          it { is_expected.to create_file('/bar/baz/pki/public').with(source: '/etc/pki/simp/x509/public') }
          it { is_expected.to create_file('/bar/baz/pki/private').with(source: '/etc/pki/simp/x509/private') }
          it { is_expected.to create_file('/bar/baz/pki/cacerts').with(source: '/etc/pki/simp/x509/cacerts') }
        end

        context 'with pki => false and specified destination and alternate source' do
          let(:params) { { pki: false, destination: '/bar/baz', source: '/some/certs' } }

          it { is_expected.to compile.with_all_deps }
          it { is_expected.to create_file('/bar/baz/pki/public').with(source: '/some/certs/public') }
          it { is_expected.to create_file('/bar/baz/pki/private').with(source: '/some/certs/private') }
          it { is_expected.to create_file('/bar/baz/pki/cacerts').with(source: '/some/certs/cacerts') }
        end

        context 'with pki => false and no specified destination' do
          let(:params) { { pki: false } }

          it do
            expect {
              is_expected.to compile
            }.to raise_error(%r{You must specify a \$destination})
          end
        end

        context 'with pki => true and no specified destination' do
          let(:params) { { pki: true } }

          it { is_expected.not_to contain_class('pki') }
          it_behaves_like 'pki true'
        end

        context 'with pki => true and specified destination' do
          let(:params) { { pki: true, destination: '/bar/baz' } }

          it { is_expected.to create_notify('pki_copy_foo') }
          it { is_expected.not_to contain_class('pki') }
          it_behaves_like 'pki true'
        end

        context 'with pki => simp and pki::purge_key_dirs set in Hiera' do
          let(:hieradata) { 'pki_purge_key_dirs' }
          let(:params) { { pki: 'simp' } }

          it { is_expected.to compile.with_all_deps }

          ['public', 'private'].each do |dir|
            it {
              is_expected.to create_file("/etc/pki/simp_apps/foo/x509/#{dir}")
                .with_recurse(true).with_purge(true).with_force(true).with_backup(false)
            }
          end

          it { is_expected.to create_file('/etc/pki/simp_apps/foo/x509/cacerts').without_purge }
        end

        context 'with pki => true and the pki class declared with purge_key_dirs => true' do
          let(:pre_condition) { "class { 'pki': purge_key_dirs => true }" }
          let(:params) { { pki: true } }

          it { is_expected.to compile.with_all_deps }
          it { is_expected.to create_file('/etc/pki/simp_apps/foo/x509/private').with_purge(true) }
          it { is_expected.to create_file('/etc/pki/simp_apps/foo/x509/public').with_purge(true) }
          it { is_expected.to contain_pki__copy('foo').that_requires('Class[pki]') }
        end

        context 'with pki => true and the pki class declared without purging' do
          let(:pre_condition) { 'include pki' }
          let(:params) { { pki: true } }

          it { is_expected.to create_file('/etc/pki/simp_apps/foo/x509/private').without_purge }
          it { is_expected.not_to contain_pki__copy('foo').that_requires('Class[pki]') }
        end

        context 'with pki => true, pki::purge_key_dirs set in Hiera and no pki class' do
          let(:hieradata) { 'pki_purge_key_dirs' }
          let(:params) { { pki: true } }

          it { is_expected.to compile.with_all_deps }
          it { is_expected.not_to contain_class('pki') }
          it { is_expected.to create_file('/etc/pki/simp_apps/foo/x509/private').without_purge }
        end

        context 'with pki => true and a source other than the pki class base' do
          let(:pre_condition) { "class { 'pki': purge_key_dirs => true }" }
          let(:params) { { pki: true, source: '/some/certs' } }

          it { is_expected.to create_file('/etc/pki/simp_apps/foo/x509/private').without_purge }
          it { is_expected.to create_file('/etc/pki/simp_apps/foo/x509/public').without_purge }
        end

        context 'with pki => false and the pki class purging' do
          let(:pre_condition) { "class { 'pki': purge_key_dirs => true }" }
          let(:params) { { pki: false, destination: '/bar/baz' } }

          it { is_expected.to create_file('/bar/baz/pki/private').without_purge }
          it { is_expected.to create_file('/bar/baz/pki/public').without_purge }
        end

        context 'with pki => simp' do
          let(:params) { { pki: 'simp' } }

          it { is_expected.to contain_class('pki') }
          it_behaves_like 'pki true'
        end
      end
    end
  end
end
