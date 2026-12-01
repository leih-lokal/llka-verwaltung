import { pageTitle } from 'ember-page-title';
import KeyboardShortcutsProvider from '@/components/keyboard-shortcuts/keyboard-shortcuts-provider';
import KeyboardShortcutsReference from '@/components/keyboard-shortcuts/keyboard-shortcuts-reference';
import IdentityPicker from '@/components/layout/identity-picker';
import Navbar from '@/components/layout/navbar';
import GlobalCommandMenu from '@/components/search/global-command-menu';
import QuickFindModal from '@/components/search/quick-find-modal';
import SequentialModeModal from '@/components/sequential-mode/sequential-mode-modal';
import { Toaster } from '@/components/ui/sonner';

<template>
  {{pageTitle "LLKA-V"}}
  <div class="flex h-screen flex-col antialiased">
    <Navbar><IdentityPicker /></Navbar>
    <main class="flex-1 overflow-y-auto pt-16">
      {{outlet}}
    </main>
    <GlobalCommandMenu />
    <QuickFindModal />
    <SequentialModeModal />
    <KeyboardShortcutsReference />
    <KeyboardShortcutsProvider />
  </div>
  <Toaster @position="bottom-left" />
</template>
