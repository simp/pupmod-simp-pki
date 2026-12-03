require 'spec_helper'

shared_examples_for 'pki = simp', :compile do
  it { is_expected.to create_class('pki') }
  it { is_expected.to compile.with_all_deps }
  it { is_expected.to create_file('/etc/pki/simp').with_ensure('directory') }
  it { is_expected.to create_file('/etc/pki/simp/x509').with_ensure('directory') }
  it { is_expected.to create_file('/etc/pki/simp/x509/private').with_ensure('directory').without_purge.without_recurse }
  it { is_expected.to create_file('/etc/pki/simp/x509/public').with_ensure('directory').without_purge.without_recurse }

  it {
    is_expected.to create_file('/etc/pki/simp/x509/private/test.example.domain.pem')
      .with_source('puppet:///modules/pki_files/keydist/test.example.domain/test.example.domain.pem')
  }

  it {
    is_expected.to create_file('/etc/pki/simp/x509/public/test.example.domain.pub')
      .with_source('puppet:///modules/pki_files/keydist/test.example.domain/test.example.domain.pub')
  }

  it { is_expected.to create_file('/etc/pki/simp/x509/cacerts').with_ensure('directory') }
end

describe 'pki' do
  on_supported_os.each do |os, os_facts|
    let(:facts) do
      os_facts[:networking][:fqdn] = 'test.example.domain'
      os_facts
    end
    let(:node) { 'test.example.domain' }

    context "on #{os}" do
      context 'with default parameters' do
        it { is_expected.not_to contain_class('auditd') }
        it { is_expected.to have_exec_resource_count(0) }
        it_behaves_like 'pki = simp'
      end

      context 'with auditd => true' do
        let(:params) { { auditd: true } }

        it { is_expected.to contain_class('auditd') }
        it_behaves_like 'pki = simp'
      end

      context 'with purge_key_dirs => true' do
        let(:params) { { purge_key_dirs: true } }

        # The key directories themselves are managed exactly as before
        it_behaves_like 'pki = simp'

        { 'private' => 'pem', 'public' => 'pub' }.each do |dir, ext|
          context "the #{dir} purge" do
            let(:find) do
              ['/usr/bin/find', "/etc/pki/simp/x509/#{dir}", '-mindepth', '1', '-maxdepth', '1', '!', '-name', "test.example.domain.#{ext}"]
            end

            it {
              is_expected.to create_exec("pki purge /etc/pki/simp/x509/#{dir}").with(
                command: find + ['-exec', '/usr/bin/rm', '-rf', '--', '{}', '+'],
                unless: [find + ['-exec', '/usr/bin/false', '{}', '+']],
              )
            }

            # A failure retrieving either key skips the purge of both directories
            it {
              is_expected.to create_exec("pki purge /etc/pki/simp/x509/#{dir}")
                .that_requires('File[/etc/pki/simp/x509/private/test.example.domain.pem]')
                .that_requires('File[/etc/pki/simp/x509/public/test.example.domain.pub]')
            }
          end
        end
      end

      context 'with purge_key_dirs => true and a certname that is not the FQDN' do
        let(:params) { { purge_key_dirs: true, certname: 'new.example.domain' } }

        it { is_expected.to compile.with_all_deps }

        it {
          is_expected.to create_exec('pki purge /etc/pki/simp/x509/private').with_command(
            [
              '/usr/bin/find', '/etc/pki/simp/x509/private', '-mindepth', '1', '-maxdepth', '1',
              '!', '-name', 'new.example.domain.pem', '!', '-name', 'test.example.domain.pem',
              '-exec', '/usr/bin/rm', '-rf', '--', '{}', '+'
            ],
          )
        }

        it {
          is_expected.to create_exec('pki purge /etc/pki/simp/x509/public')
            .that_requires('File[/etc/pki/simp/x509/private/new.example.domain.pem]')
            .that_requires('File[/etc/pki/simp/x509/public/new.example.domain.pub]')
        }
      end

      context 'with purge_key_dirs => true and glob characters in the certname' do
        let(:params) { { purge_key_dirs: true, certname: 'odd*name?[x]' } }

        it {
          is_expected.to create_exec('pki purge /etc/pki/simp/x509/private')
            .with_command(
              [
                '/usr/bin/find', '/etc/pki/simp/x509/private', '-mindepth', '1', '-maxdepth', '1',
                '!', '-name', 'odd\\*name\\?\\[x].pem', '!', '-name', 'test.example.domain.pem',
                '-exec', '/usr/bin/rm', '-rf', '--', '{}', '+'
              ],
            )
        }
      end

      context 'with key sources that are not puppet:///modules/ URLs' do
        let(:params) do
          {
            purge_key_dirs: true,
            pki: false,
            private_key_source: 'https://keys.example.domain/test.example.domain.pem',
            public_key_source: 'https://keys.example.domain/test.example.domain.pub',
          }
        end

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to create_exec('pki purge /etc/pki/simp/x509/private') }
        it { is_expected.to create_exec('pki purge /etc/pki/simp/x509/public') }
      end

      [true, false].each do |pki|
        context "with pki => #{pki}" do
          let(:params) { { pki: pki } }

          it { is_expected.to create_file('/etc/pki/simp').with_ensure('directory') }
          it { is_expected.to create_file('/etc/pki/simp/x509/private/test.example.domain.pem').with_source('puppet:///modules/pki/keydist/test.example.domain/test.example.domain.pem') }
          it { is_expected.to create_file('/etc/pki/simp/x509/public/test.example.domain.pub').with_source('puppet:///modules/pki/keydist/test.example.domain/test.example.domain.pub') }
          it { is_expected.to create_file('/etc/pki/simp/x509/cacerts').with_ensure('directory') }
        end
      end
    end
  end
end
